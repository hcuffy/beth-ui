import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusDismissAndScopeTests {
    private func enabled(storing: Bool = false) throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make(storing: storing)
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        return fixture
    }

    @Test func dismissingAnEntryClearsItAndTheReminder() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        let entry = try #require(fixture.store.pendingEntries.first)
        fixture.store.dismiss(entry)
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(!fixture.store.showsReminder)
    }

    @Test func aDismissedMessageIsNotAnsweredAgainAfterARestart() async throws {
        let fixture = try enabled(storing: true)
        defer { fixture.cleanUp() }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        let entry = try #require(fixture.store.pendingEntries.first)
        fixture.store.dismiss(entry)
        let postsBefore = fixture.client.posts.count
        let restarted = try FocusStoreFixture.make(directory: fixture.directory, suite: fixture.suite)
        restarted.client.configure { state in
            state.channels = [FocusFixtures.channel()]
            state.histories = ["D000A": [FocusFixtures.message("1800000100.000100")]]
        }
        await restarted.store.poll()
        #expect(restarted.store.pendingEntries.isEmpty)
        #expect(restarted.client.posts.isEmpty)
        #expect(postsBefore == 1)
    }

    @Test func aDismissedChatIsAnsweredAgainOnlyInANewSession() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        let entry = try #require(fixture.store.pendingEntries.first)
        fixture.store.dismiss(entry)
        fixture.incoming("1800000500.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        fixture.store.setEnabled(false)
        fixture.clock.advance(by: 550)
        fixture.store.setEnabled(true)
        fixture.incoming("1800000600.000100")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.count == 1)
        #expect(fixture.client.posts.count == 2)
    }

    @Test func dismissingAnUnknownEntryChangesNothing() throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.store.dismiss(FocusFixtures.entry())
        #expect(fixture.store.pendingEntries.isEmpty)
    }

    @Test func aTokenWithoutTheSendScopeBlocksBeforeAnyReply() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.scopes = ["im:history", "im:read"] }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        #expect(fixture.store.status == .problem(.needsSendScope))
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func checkAgainClearsTheScopeProblemOnceTheScopeIsGranted() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.scopes = ["im:history"] }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        #expect(fixture.store.status == .problem(.needsSendScope))
        fixture.client.configure { $0.scopes = ["im:history", "chat:write"] }
        fixture.store.retry()
        #expect(await waitUntil { fixture.client.posts.count == 1 })
        #expect(await waitUntil { fixture.store.status != .problem(.needsSendScope) })
    }

    @Test func unknownScopesDoNotBlock() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }

    @Test func notConnectedStatusPointsToTheAccountsSettings() {
        #expect(FocusStatus.problem(.notConnected).line == "Add a Slack token in Settings → Accounts.")
    }
}
