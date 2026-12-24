import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationSendFailureTests {
    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        return fixture
    }

    @Test func aMissingSendScopeSendsNothingAndSaysSo() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.scopes = ["search:read", "im:history"] }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.status == .problem(.needsSendScope))
        #expect(fixture.store.status.line == "Vacation Mode needs the Slack chat:write scope.")
    }

    @Test func aRejectedSendScopeStopsSendsAndRetryClearsIt() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .missingScope(needed: "chat:write") }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.status == .problem(.needsSendScope))
        fixture.client.direct.configure { $0.postError = nil }
        fixture.store.retry()
        #expect(await eventually { fixture.client.posts.count == 2 })
    }

    @Test func aFailedSendIsRetriedAfterTheBackoff() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .remote(code: "channel_not_found") }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.replied.isEmpty)
        fixture.client.direct.configure { $0.postError = nil }
        fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.replied.map(\.key) == ["dm:D000A"])
    }

    @Test func aReplyThatArrivedDespiteAnErrorIsNotSentTwice() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .transport(message: "The connection was lost.") }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        let delivered = FocusFixtures.own("1800000060.000999", text: "I'm currently on vacation and away from Slack.")
        fixture.client.direct.add(delivered, to: "D000A")
        fixture.client.direct.configure { $0.postError = nil }
        fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.replied.map(\.key) == ["dm:D000A"])
    }

    @Test func checkingAgainKeepsTheBackoffOfAFailedMentionReply() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        fixture.client.direct.configure { $0.postError = .transport(message: "The connection was lost.") }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        fixture.store.retry()
        await settle()
        fixture.store.retry()
        await settle()
        #expect(fixture.client.posts.count == 1)
        fixture.client.direct.configure { $0.postError = nil }
        fixture.clock.advance(by: VacationStore.failureBackoff + 1)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
    }

    @Test func checkingAgainKeepsTheRateLimit() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.readError = .rateLimited(retryAfterSeconds: 120) }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let calls = fixture.client.direct.directChannelCalls
        fixture.store.retry()
        await settle()
        #expect(fixture.client.direct.directChannelCalls == calls)
    }

    @Test func aRejectedTokenStopsSendingAndShowsTheProblem() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.readError = .unauthorized }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.status == .problem(.message("Slack rejected the token.")))
    }

    @Test func aRateLimitPausesTheChecks() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.readError = .rateLimited(retryAfterSeconds: 120) }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let calls = fixture.client.direct.directChannelCalls
        await fixture.store.poll()
        #expect(fixture.client.direct.directChannelCalls == calls)
        fixture.client.direct.configure { $0.readError = nil }
        fixture.clock.advance(by: 121)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }
}
