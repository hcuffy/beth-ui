import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusBackgroundWorkTests {
    private final class Flags {
        var values: [Bool] = []
    }

    private func started(_ fixture: FocusStoreFixture) -> Flags {
        let flags = Flags()
        fixture.store.onBackgroundWorkChanged = { flags.values.append($0) }
        fixture.store.start()
        return flags
    }

    @Test func nothingRunsWhileFocusIsOffAndNothingIsPending() throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let flags = started(fixture)
        #expect(flags.values.isEmpty)
    }

    @Test func turningFocusOnStartsBackgroundWorkAndOffStopsIt() throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let flags = started(fixture)
        fixture.store.setEnabled(true)
        fixture.store.setEnabled(false)
        #expect(flags.values == [true, false])
    }

    @Test func pendingEntriesKeepBackgroundWorkGoingAfterFocusTurnsOff() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.incoming("1800000050.000100")
        let flags = started(fixture)
        fixture.store.setEnabled(true)
        #expect(await waitUntil { fixture.store.pendingEntries.count == 1 })
        fixture.store.setEnabled(false)
        #expect(flags.values == [true])
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(flags.values == [true, false])
    }

    @Test func theLoopPollsWithoutAnyViewerAndStopsWhenIdle() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        var dependencies = FocusStoreDependencies(makeClient: { fixture.client })
        dependencies.activeInterval = .milliseconds(15)
        dependencies.idleInterval = .milliseconds(15)
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        let store = FocusStore(settings: fixture.settings, dependencies: dependencies)
        store.start()
        store.setEnabled(true)
        #expect(await waitUntil { fixture.client.directChannelCalls >= 3 })
        store.setEnabled(false)
        try await Task.sleep(for: .milliseconds(80))
        let stopped = fixture.client.directChannelCalls
        try await Task.sleep(for: .milliseconds(100))
        #expect(fixture.client.directChannelCalls == stopped)
    }

    @Test func pendingEntriesAndTheStartTimeSurviveARestartWithoutDuplicateReplies() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let restarted = try FocusStoreFixture.make(directory: fixture.directory, suite: fixture.suite)
        restarted.client.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.histories = ["D000A": [FocusFixtures.message("1800000050.000100"), FocusFixtures.message("1800000070.000100")]]
        }
        restarted.store.load()
        #expect(restarted.store.pendingEntries.count == 1)
        #expect(restarted.store.isEnabled)
        await restarted.store.poll()
        #expect(restarted.client.posts.isEmpty)
        #expect(restarted.store.pendingEntries.count == 1)
    }

    @Test func theEntriesAreRemovedFromTheFileOnceAnswered() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.store.poll()
        let storage = FocusPendingStorage(paths: BethSupportPaths(directory: fixture.directory))
        #expect(try storage.load().entries.isEmpty)
        #expect(try storage.load().focusStartedAt == FocusFixtures.started)
    }
}
