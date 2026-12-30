import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusSendFailureTests {
    private func prepared() throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make()
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        return fixture
    }

    @Test func aMissingSendScopeSendsNothingMoreAndShowsTheStatus() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .missingScope(needed: "chat:write") }
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(fixture.store.status == .problem(.needsSendScope))
        #expect(fixture.store.status.line == "Focus auto-reply needs the Slack chat:write scope.")
        #expect(fixture.store.isEnabled)
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }

    @Test func retryTriesAgainOnceTheScopeIsThere() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .missingScope(needed: "chat:write") }
        await fixture.store.poll()
        fixture.client.configure { $0.postError = nil }
        fixture.store.retry()
        #expect(await waitUntil { fixture.store.pendingEntries.count == 1 })
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.status != .problem(.needsSendScope))
    }

    @Test func aFailedSendCreatesNoPendingEntryAndShowsTheError() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .remote(code: "channel_not_found") }
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(fixture.store.status == .problem(.message("Slack answered with the error channel_not_found.")))
    }

    @Test func aFailedSendIsNotRetriedOnEveryPoll() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .remote(code: "channel_not_found") }
        for _ in 0..<4 { await fixture.store.poll() }
        #expect(fixture.client.posts.count == 1)
    }

    @Test func aRateLimitHoldsBackSendingWithoutDuplicates() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .rateLimited(retryAfterSeconds: 30) }
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.pendingEntries.isEmpty)
    }

    @Test func aLostAnswerIsAdoptedInsteadOfSendingTwice() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .transport(message: "timed out") }
        await fixture.store.poll()
        let attempted = try #require(fixture.client.posts.first)
        fixture.client.add(FocusFixtures.own("1800000060.000100", text: attempted.text), to: "D000A")
        fixture.client.configure { $0.postError = nil }
        fixture.store.retry()
        #expect(await waitUntil { fixture.store.pendingEntries.count == 1 })
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.pendingEntries.first?.autoReplyTs == "1800000060.000100")
        #expect(fixture.store.pendingEntries.first?.incomingMessageTs == "1800000050.000100")
    }

    @Test func aLateCopyOfAnEarlierTryIsNotTakenForMyAnswer() async throws {
        let fixture = try prepared()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .remote(code: "internal_error") }
        await fixture.store.poll()
        let first = try #require(fixture.client.posts.first?.text)
        fixture.client.configure { $0.postError = nil }
        fixture.store.retry()
        #expect(await waitUntil { fixture.store.pendingEntries.count == 1 })
        fixture.client.add(FocusFixtures.own("1800000065.000100", text: first), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.count == 1)
    }

    @Test func aRemovedSlackTokenKeepsThePendingEntriesAndShowsTheStatus() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let entry = FocusFixtures.entry()
        let storage = FocusPendingStorage(paths: BethSupportPaths(directory: fixture.directory))
        try storage.save(FocusPendingState(entries: [entry]))
        var dependencies = FocusStoreDependencies(makeClient: { nil }, storage: storage)
        dependencies.now = { FocusFixtures.started }
        let store = FocusStore(settings: fixture.settings, dependencies: dependencies)
        store.setEnabled(true)
        await store.poll()
        #expect(store.pendingEntries == [entry])
        #expect(store.status == .problem(.notConnected))
    }
}
