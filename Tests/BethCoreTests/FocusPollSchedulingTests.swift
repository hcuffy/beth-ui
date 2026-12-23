import Testing

@testable import BethCore

@MainActor
struct FocusPollSchedulingTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeFixture(supervisor: FeatureSupervisor? = nil) throws -> FocusStoreFixture {
        let sleeper = sleeper
        return try FocusStoreFixture.make(
            supervision: FocusSupervision(
                supervisor: supervisor ?? self.supervisor, sleep: { try await sleeper.sleep($0) }, activeInterval: .seconds(60),
                idleInterval: .seconds(120)))
    }

    @Test func anEnabledFocusPollsEverySixtySeconds() async throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(60)])
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        fixture.store.setEnabled(false)
    }

    @Test func turningFocusOffEndsThePoll() async throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        #expect(await eventually { sleeper.durations.count == 1 })
        fixture.store.setEnabled(false)
        sleeper.wake()
        await settle()
        #expect(sleeper.durations.count == 1)
    }

    @Test func aDisabledFocusWithoutPendingEntriesNeverPolls() async throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.store.start()
        await settle()
        #expect(sleeper.durations.isEmpty)
    }

    @Test func safeModeKeepsFocusFromPolling() async throws {
        let fixture = try makeFixture(supervisor: makeSupervisor(isSafeModeRequested: true))
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        await settle()
        #expect(sleeper.durations.isEmpty)
        fixture.store.setEnabled(false)
    }

    @Test func focusAppearsInTheWatchedList() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        #expect(supervisor.supervisedFeatures.contains(.focus))
    }
}
