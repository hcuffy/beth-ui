import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationMentionSafetyTests {
    private let mention = "1800000050.000100"

    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.store.setEnabled(true)
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        return fixture
    }

    private func pollRepeatedly(_ fixture: VacationStoreFixture) async {
        for _ in 0..<6 {
            await fixture.store.poll()
            fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        }
    }

    @Test func unclearFailuresStopAfterTheAttemptCap() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .transport(message: "The connection was lost.") }
        await pollRepeatedly(fixture)
        #expect(fixture.client.posts.count == VacationStore.maximumMentionAttempts)
    }

    @Test func anUnclearFailureIsNotRetriedWhenTheThreadCannotBeRead() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.threadError = .missingScope(needed: "channels:history") }
        fixture.client.direct.configure { $0.postError = .http(status: 500) }
        await pollRepeatedly(fixture)
        #expect(fixture.client.posts.count == 1)
    }

    @Test func aDeliveredReplyWithALostResponseClosesTheThread() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .transport(message: "The connection was lost.") }
        await fixture.store.poll()
        let note = FocusFixtures.own("1800000060.000100", text: fixture.store.replyPreview)
        fixture.client.configure { $0.threads = ["C000A:1800000050.000100": [note]] }
        fixture.client.direct.configure { $0.postError = nil }
        fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        await fixture.store.poll()
        #expect(fixture.store.replied.map(\.key) == ["thread:C000A:1800000050.000100"])
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000090.000100", thread: "1800000050.000100")] }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }

    @Test func aThreadTheUserAnsweredIsSkipped() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let own = FocusFixtures.own("1800000060.000100", text: "On it")
        fixture.client.configure { $0.threads = ["C000A:1800000050.000100": [own]] }
        await pollRepeatedly(fixture)
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.replied.isEmpty)
    }

    @Test func aFailedThreadCheckSendsNothing() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.threadError = .transport(message: "offline") }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func theClientReadsEveryThreadPage() async throws {
        let transport = FakeSlackTransport { method, query in
            guard method == "conversations.replies" else { return SlackFixtures.respond(method, query) }
            return query["cursor"] == nil
                ? SlackFixtures.json(#"{"ok":true,"messages":[{"ts":"1","user":"U000A"}],"response_metadata":{"next_cursor":"b"}}"#)
                : SlackFixtures.json(#"{"ok":true,"messages":[{"ts":"2","user":"U000ME"}]}"#)
        }
        let slack = SlackClient(token: "test-token", transport: transport)
        let messages = try await slack.threadMessages(in: "C000A", rootTs: "1", since: mention)
        #expect(messages.map(\.userId) == ["U000A", "U000ME"])
    }
}
