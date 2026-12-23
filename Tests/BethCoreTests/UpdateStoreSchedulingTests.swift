import Testing

@testable import BethCore

@MainActor
struct UpdateStoreSchedulingTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeHarness(supervisor: FeatureSupervisor? = nil) throws -> UpdateStoreHarness {
        var options = UpdateStoreHarness.Options()
        options.supervisor = supervisor ?? self.supervisor
        let sleeper = sleeper
        options.sleep = { try await sleeper.sleep($0) }
        return try UpdateStoreHarness.make(options)
    }

    @Test func theFirstCheckWaitsFifteenSecondsThenTheNextOnesWaitAnHour() async throws {
        let harness = try makeHarness()
        defer { harness.cleanUp() }
        harness.store.startAutomaticChecks()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(15)])
        #expect(harness.store.state == .idle)
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(15), .seconds(3600)])
        #expect(harness.store.state.release?.tag == "v0.2.0")
        harness.store.stopAutomaticChecks()
    }

    @Test func startingTwiceKeepsOneSchedule() async throws {
        let harness = try makeHarness()
        defer { harness.cleanUp() }
        harness.store.startAutomaticChecks()
        harness.store.startAutomaticChecks()
        #expect(await eventually { sleeper.durations.count == 1 })
        await settle()
        #expect(sleeper.durations.count == 1)
        harness.store.stopAutomaticChecks()
    }

    @Test func stoppingEndsTheScheduleBeforeTheFirstCheck() async throws {
        let harness = try makeHarness()
        defer { harness.cleanUp() }
        harness.store.startAutomaticChecks()
        #expect(await eventually { sleeper.durations.count == 1 })
        harness.store.stopAutomaticChecks()
        sleeper.wake()
        await settle()
        #expect(harness.store.state == .idle)
    }

    @Test func safeModeAllowsUpdateChecks() async throws {
        let harness = try makeHarness(supervisor: makeSupervisor(isSafeModeRequested: true))
        defer { harness.cleanUp() }
        harness.store.startAutomaticChecks()
        #expect(await eventually { sleeper.durations.count == 1 })
        harness.store.stopAutomaticChecks()
    }

    @Test func aQuarantinedUpdateCheckNeverRuns() async throws {
        let quarantined = makeSupervisor(failedStarts: 3, during: .updates)
        let harness = try makeHarness(supervisor: quarantined)
        defer { harness.cleanUp() }
        harness.store.startAutomaticChecks()
        await settle()
        #expect(sleeper.durations.isEmpty)
        #expect(harness.store.state == .idle)
    }

    @Test func updatesAppearInTheWatchedList() throws {
        let harness = try makeHarness()
        defer { harness.cleanUp() }
        #expect(supervisor.supervisedFeatures.contains(.updates))
    }
}
