import Testing

@testable import BethCore

@MainActor
struct CalendarTickSchedulingTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeHarness(supervisor: FeatureSupervisor? = nil) throws -> CalendarHarness {
        let sleeper = sleeper
        return try CalendarHarness.make(
            supervision: CalendarSupervision(supervisor: supervisor ?? self.supervisor, sleep: { try await sleeper.sleep($0) }))
    }

    @Test func theTickWaitsThirtySecondsBeforeTheFirstRunAndEveryRoundAfter() async throws {
        let harness = try makeHarness()
        harness.store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(30)])
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(30), .seconds(30)])
        harness.store.stop()
    }

    @Test func stoppingTheStoreEndsTheTick() async throws {
        let harness = try makeHarness()
        harness.store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        harness.store.stop()
        sleeper.wake()
        await settle()
        #expect(sleeper.durations.count == 1)
    }

    @Test func startingAgainWhileRunningKeepsOneTick() async throws {
        let harness = try makeHarness()
        harness.store.start()
        harness.store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        await settle()
        #expect(sleeper.durations.count == 1)
        harness.store.stop()
    }

    @Test func aQuarantinedCalendarNeverTicks() async throws {
        let harness = try makeHarness(supervisor: makeSupervisor(failedStarts: 3, during: .calendar))
        harness.store.start()
        await settle()
        #expect(sleeper.durations.isEmpty)
        harness.store.stop()
    }

    @Test func theCalendarAppearsInTheWatchedList() throws {
        _ = try makeHarness()
        #expect(supervisor.supervisedFeatures.contains(.calendar))
    }
}
