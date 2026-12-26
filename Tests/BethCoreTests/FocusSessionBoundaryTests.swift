import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct FocusSessionBoundaryTests {
    private func replied() async throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make()
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        return fixture
    }

    private func restartSession(_ fixture: FocusStoreFixture) {
        fixture.store.setEnabled(false)
        fixture.clock.advance(by: 600)
        fixture.store.setEnabled(true)
    }

    private func expectReplyToNewMessage(_ fixture: FocusStoreFixture) async {
        fixture.incoming("1800000700.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
    }

    @Test func anAnswerFromBeforeTheNewSessionDoesNotHandleTheChat() async throws {
        let fixture = try await replied()
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(false)
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        fixture.clock.advance(by: 600)
        fixture.store.setEnabled(true)
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(fixture.store.handledChannelIds.isEmpty)
        await expectReplyToNewMessage(fixture)
    }

    @Test func dismissingAnEarlierSessionsEntryDoesNotHandleTheChat() async throws {
        let fixture = try await replied()
        defer { fixture.cleanUp() }
        restartSession(fixture)
        fixture.store.dismiss(try #require(fixture.store.pendingEntries.first))
        #expect(fixture.store.handledChannelIds.isEmpty)
        await expectReplyToNewMessage(fixture)
    }

    @Test func aSendThatFinishesInANewSessionDoesNotHandleTheChat() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let (store, clock) = (fixture.store, fixture.clock)
        fixture.client.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.onPost = {
                await MainActor.run {
                    store.setEnabled(false)
                    clock.advance(by: 600)
                    store.setEnabled(true)
                }
            }
        }
        store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await store.poll()
        fixture.client.configure { $0.onPost = nil }
        #expect(store.handledChannelIds.isEmpty)
        store.dismiss(try #require(store.pendingEntries.first))
        #expect(store.handledChannelIds.isEmpty)
        await expectReplyToNewMessage(fixture)
    }

    @Test func aFailedSendLeavesTheChatUnhandled() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.postError = .remote(code: "fatal_error")
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.handledChannelIds.isEmpty)
        fixture.client.configure { $0.postError = nil }
        fixture.store.channelBackoff.removeAll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.handledChannelIds == ["D000A"])
    }

    @Test func aToggleDuringAnAnswerCheckDoesNotHandleTheChatInTheNewSession() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let (store, clock) = (fixture.store, fixture.clock)
        fixture.client.configure { $0.channels = [FocusFixtures.channel(), FocusFixtures.channel("D000B", user: "U000B")] }
        store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        fixture.incoming("1800000051.000100", in: "D000B", from: "U000B")
        await store.poll()
        #expect(store.pendingEntries.count == 2)
        store.handledChannelIds.removeAll()
        for channel in ["D000A", "D000B"] {
            fixture.client.add(FocusFixtures.own("1800000100.000100"), to: channel)
        }
        let checks = Mutex(0)
        fixture.client.configure {
            $0.onHistory = {
                guard
                    checks.withLock({
                        $0 += 1; return $0
                    }) == 2
                else { return }
                await MainActor.run {
                    store.setEnabled(false)
                    clock.advance(by: 600)
                    store.setEnabled(true)
                }
            }
        }
        await store.removeAnswered(using: fixture.client, ownUserId: FocusFixtures.ownUserId)
        #expect(store.pendingEntries.isEmpty)
        #expect(store.handledChannelIds.isEmpty)
    }
}
