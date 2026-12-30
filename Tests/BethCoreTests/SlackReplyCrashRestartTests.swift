import Foundation
import Synchronization
import Testing

@testable import BethCore

final class CrashSnapshot: Sendable {
    private let path: String
    private let saved = Mutex<Data?>(nil)

    init(path: String) {
        self.path = path
    }

    func capture() {
        saved.withLock { $0 = FileManager.default.contents(atPath: path) }
    }

    func restore() throws {
        let data = try #require(saved.withLock { $0 })
        try data.write(to: URL(fileURLWithPath: path))
    }
}

extension FakeFocusSlack {
    func hideOwnMessages() {
        configure { state in
            state.histories = state.histories.mapValues { $0.filter { $0.userId != FocusFixtures.ownUserId } }
        }
    }
}

@MainActor
struct SlackReplyCrashRestartTests {
    private func crashDuringPost(_ fixture: VacationStoreFixture) async throws {
        let snapshot = CrashSnapshot(path: BethSupportPaths(directory: fixture.directory).vacation)
        fixture.client.direct.configure { $0.onPost = { snapshot.capture() } }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        try snapshot.restore()
        fixture.client.direct.configure { $0.onPost = nil }
        fixture.client.direct.hideOwnMessages()
    }

    @Test func aCrashedVacationDirectReplyIsNotSentAgain() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        try await crashDuringPost(fixture)
        let restarted = try fixture.restarted()
        await restarted.store.poll()
        #expect(restarted.client.posts.count == 1)
        #expect(restarted.store.replied.map(\.key) == ["dm:D000A"])
    }

    @Test func aCrashedVacationMentionReplyIsNotSentAgain() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        fixture.client.configure {
            $0.mentions = [VacationFixtures.mention("1800000050.000100")]
            $0.threadError = .missingScope(needed: "channels:history")
        }
        try await crashDuringPost(fixture)
        let restarted = try fixture.restarted()
        await restarted.store.poll()
        #expect(restarted.client.posts.count == 1)
        #expect(restarted.store.replied.map(\.key) == ["thread:C000A:1800000050.000100"])
    }

    @Test func aCrashedFocusReplyIsNotSentAgainAndKeepsTheReminder() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        let snapshot = CrashSnapshot(path: BethSupportPaths(directory: fixture.directory).focusPending)
        fixture.client.configure { $0.onPost = { snapshot.capture() } }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        try snapshot.restore()
        let saved = try String(contentsOfFile: BethSupportPaths(directory: fixture.directory).focusPending, encoding: .utf8)
        #expect(saved.contains("attempts"))
        #expect(!saved.contains(fixture.client.posts.first?.text ?? ""))
        fixture.client.configure { $0.onPost = nil }
        fixture.client.hideOwnMessages()
        let restarted = try restartedFocus(fixture)
        await restarted.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(restarted.pendingEntries.map(\.channelId) == ["D000A"])
    }

    @Test func aRefusedReplyIsStillSentAfterARestart() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.postError = .remote(code: "channel_not_found")
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.client.direct.configure { $0.postError = nil }
        let restarted = try fixture.restarted()
        await restarted.store.poll()
        #expect(restarted.client.posts.count == 2)
    }

    @Test(arguments: ["fatal_error", "internal_error"])
    func aVacationReplySlackMayHaveTakenIsNotSentAgainAfterARestart(code: String) async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.postError = .remote(code: code)
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.client.direct.configure { $0.postError = nil }
        let restarted = try fixture.restarted()
        await restarted.store.poll()
        #expect(restarted.client.posts.count == 1)
    }

    @Test func aRefusedRetryDoesNotForgetTheUnclearVacationReply() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.postError = .transport(message: "timed out")
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.client.direct.configure { $0.postError = .remote(code: "channel_not_found") }
        fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        fixture.client.direct.configure { $0.postError = nil }
        let restarted = try fixture.restarted()
        await restarted.store.poll()
        #expect(restarted.client.posts.count == 2)
    }

    @Test(arguments: [SlackError.transport(message: "timed out"), .remote(code: "fatal_error"), .remote(code: "internal_error")])
    func anUnclearFocusReplyIsNotSentAgainAndALateCopyKeepsTheReminder(error: SlackError) async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.postError = error
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let text = try #require(fixture.client.posts.first?.text)
        fixture.client.configure { $0.postError = nil }
        let restarted = try restartedFocus(fixture)
        await restarted.poll()
        #expect(restarted.pendingEntries.map(\.channelId) == ["D000A"])
        fixture.client.add(FocusFixtures.own("1800000060.000100", text: text), to: "D000A")
        await restarted.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(restarted.pendingEntries.map(\.channelId) == ["D000A"])
        fixture.client.add(FocusFixtures.own("1800000070.000100", text: "On my way"), to: "D000A")
        await restarted.poll()
        #expect(restarted.pendingEntries.isEmpty)
    }

    @Test func aTruncatedConversationListIsShownForAutoReplies() async throws {
        let vacation = try VacationStoreFixture.make()
        let focus = try FocusStoreFixture.make()
        defer {
            vacation.cleanUp()
            focus.cleanUp()
        }
        vacation.client.direct.configure { $0.isListTruncated = true }
        focus.client.configure { $0.isListTruncated = true }
        vacation.store.setEnabled(true)
        focus.store.setEnabled(true)
        await vacation.store.poll()
        await focus.store.poll()
        let line = "Slack has more direct messages than Beth reads. Some people may get no automatic reply."
        #expect(vacation.store.slackProblem == .message(line))
        #expect(focus.store.status.line == line)
    }

    private func restartedFocus(_ fixture: FocusStoreFixture) throws -> FocusStore {
        let settings = AppSettings(userDefaults: try #require(UserDefaults(suiteName: fixture.suite)))
        var dependencies = FocusStoreDependencies(
            makeClient: { [client = fixture.client] in client },
            storage: FocusPendingStorage(paths: BethSupportPaths(directory: fixture.directory)))
        dependencies.now = { [clock = fixture.clock] in clock.now }
        dependencies.timeZone = TimeZone(identifier: "UTC") ?? .current
        let restarted = FocusStore(settings: settings, dependencies: dependencies)
        restarted.load()
        return restarted
    }

    @Test func aVacationFileWithoutAttemptsStillLoads() throws {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-vacation-old-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try #"{"version":1,"replied":[{"key":"dm:D000A","repliedAt":"2027-01-15T08:00:00Z"}]}"#.write(
            toFile: paths.vacation, atomically: true, encoding: .utf8)
        #expect(try VacationStorage(paths: paths).load().replied.map(\.key) == ["dm:D000A"])
    }
}
