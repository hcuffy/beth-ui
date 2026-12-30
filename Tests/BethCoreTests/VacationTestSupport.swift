import Foundation
import Synchronization
import Testing

@testable import BethCore

enum VacationFixtures {
    static let utc = TimeZone(identifier: "UTC") ?? .current

    static var calendar: Calendar { VacationSchedule.calendar(in: utc) }

    static func day(_ offset: Int, from date: Date = FocusFixtures.started) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: offset, to: start) ?? start
    }

    static func returnDay(_ offset: Int) -> VacationReturnDay {
        VacationReturnDay(date: day(offset), calendar: calendar)
    }

    static func mention(
        _ ts: String, in channel: String = "C000A", from user: String? = "U000A", thread: String? = nil, text: String = "Hi <@U000ME>"
    ) -> SlackMentionMessage {
        var message = SlackMentionMessage(channelId: channel, ts: ts, userId: user, text: text)
        message.threadTs = thread
        return message
    }
}

final class FakeVacationSlack: SlackVacationMessaging, Sendable {
    struct State {
        var mentions: [SlackMentionMessage] = []
        var mentionError: SlackError?
        var mentionCalls = 0
        var threads: [String: [SlackDirectMessage]] = [:]
        var threadError: SlackError?
        var postsStarted = 0
        var postDelay: Duration?
    }

    let direct: FakeFocusSlack
    private let storage = Mutex(State())

    init(direct: FakeFocusSlack = FakeFocusSlack()) {
        self.direct = direct
    }

    var posts: [SlackOutgoingMessage] { direct.posts }
    var mentionCalls: Int { storage.withLock { $0.mentionCalls } }
    var postsStarted: Int { storage.withLock { $0.postsStarted } }

    func configure(_ change: (inout State) -> Void) {
        storage.withLock { change(&$0) }
    }

    func account() async throws(SlackError) -> SlackAccount { try await direct.account() }
    func firstName(ofUserId userId: String) async -> String? { await direct.firstName(ofUserId: userId) }
    func displayName(ofUserId userId: String) async -> String { await direct.displayName(ofUserId: userId) }
    func directChannelList() async throws(SlackError) -> SlackDirectChannelList { try await direct.directChannelList() }
    func post(_ message: SlackOutgoingMessage) async throws(SlackError) -> String {
        let delay = storage.withLock { state -> Duration? in
            state.postsStarted += 1
            return state.postDelay
        }
        if let delay { try? await Task.sleep(for: delay) }
        return try await direct.post(message)
    }

    func messages(in channelId: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        try await direct.messages(in: channelId, since: timestamp)
    }

    func threadMessages(in channelId: String, rootTs: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        try storage.withLock { state throws(SlackError) in
            if let error = state.threadError { throw error }
            return state.threads["\(channelId):\(rootTs)"] ?? []
        }
    }

    func mentionMessages(ofUserId userId: String, since: Date) async throws(SlackError) -> [SlackMentionMessage] {
        try storage.withLock { state throws(SlackError) in
            state.mentionCalls += 1
            if let error = state.mentionError { throw error }
            return state.mentions
        }
    }
}

@MainActor
struct VacationStoreFixture {
    let store: VacationStore
    let client: FakeVacationSlack
    let settings: AppSettings
    let suite: String
    let directory: String
    let clock: FocusTestClock

    static func make(
        directory existing: String? = nil, suite existingSuite: String? = nil, client existingClient: FakeVacationSlack? = nil,
        supervision: FocusSupervision = FocusSupervision(), timeZone: TimeZone = VacationFixtures.utc
    ) throws -> VacationStoreFixture {
        let suite = existingSuite ?? "io.github.hcuffy.beth.tests.vacation-\(UUID().uuidString)"
        let directory = existing ?? NSTemporaryDirectory() + "beth-vacation-store-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        let client = existingClient ?? FakeVacationSlack()
        let clock = FocusTestClock()
        return build(settings: settings, client: client, clock: clock, location: (suite, directory), supervision: supervision, timeZone: timeZone)
    }

    static func build(
        settings: AppSettings, client: FakeVacationSlack, clock: FocusTestClock, location: (suite: String, directory: String),
        supervision: FocusSupervision = FocusSupervision(), timeZone: TimeZone = VacationFixtures.utc
    ) -> VacationStoreFixture {
        var dependencies = VacationStoreDependencies(
            makeClient: { client }, storage: VacationStorage(paths: BethSupportPaths(directory: location.directory)))
        dependencies.now = { clock.now }
        dependencies.timeZone = timeZone
        dependencies.locale = Locale(identifier: "en_GB")
        dependencies.interval = supervision.activeInterval
        dependencies.supervisor = supervision.supervisor
        dependencies.sleep = supervision.sleep
        let store = VacationStore(settings: settings, dependencies: dependencies)
        return VacationStoreFixture(
            store: store, client: client, settings: settings, suite: location.suite, directory: location.directory, clock: clock)
    }

    func restarted(supervision: FocusSupervision = FocusSupervision()) throws -> VacationStoreFixture {
        let defaults = try #require(UserDefaults(suiteName: suite))
        return Self.build(
            settings: AppSettings(userDefaults: defaults), client: client, clock: clock, location: (suite, directory), supervision: supervision)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(atPath: directory)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    func incoming(_ ts: String, in channel: String = "D000A", from user: String = "U000A") {
        client.direct.add(FocusFixtures.message(ts, from: user), to: channel)
    }
}
