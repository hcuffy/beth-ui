import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class ScheduleCountingScanner: InsightScanning {
    private let scans = Mutex(0)

    var scanCount: Int { scans.withLock { $0 } }

    func scan(request: InsightScanRequest) async -> InsightScanResult {
        scans.withLock { $0 += 1 }
        return InsightScanResult(insights: [], skippedProtectedCount: 0)
    }
}

@MainActor
struct InsightScheduleCoordinatorTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeStore(scanner: ScheduleCountingScanner, isEnabled: Bool) throws -> InsightStore {
        let name = "beth.tests.insights.schedule.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        let settings = InsightsSettings(userDefaults: userDefaults)
        settings.isEnabled = isEnabled
        settings.schedule = .daily
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-insight-schedule-\(UUID().uuidString)")
        return InsightStore(settings: settings, storage: InsightStorage(paths: paths), scanner: scanner)
    }

    private func makeCoordinator(_ store: InsightStore, supervisor: FeatureSupervisor? = nil) -> InsightScheduleCoordinator {
        let sleeper = sleeper
        return InsightScheduleCoordinator(
            store: store, supervisor: supervisor ?? self.supervisor, sleep: { try await sleeper.sleep($0) })
    }

    @Test func anEnabledStoreScansAtOnceThenWaitsAnHour() async throws {
        let scanner = ScheduleCountingScanner()
        let store = try makeStore(scanner: scanner, isEnabled: true)
        let coordinator = makeCoordinator(store)
        coordinator.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(3600)])
        #expect(scanner.scanCount == 1)
        coordinator.stop()
    }

    @Test func aDisabledStoreNeverScansButKeepsTheSchedule() async throws {
        let scanner = ScheduleCountingScanner()
        let store = try makeStore(scanner: scanner, isEnabled: false)
        let coordinator = makeCoordinator(store)
        coordinator.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(scanner.scanCount == 0)
        coordinator.stop()
    }

    @Test func stoppingEndsTheSchedule() async throws {
        let scanner = ScheduleCountingScanner()
        let store = try makeStore(scanner: scanner, isEnabled: false)
        let coordinator = makeCoordinator(store)
        coordinator.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        coordinator.stop()
        sleeper.wake()
        await settle()
        #expect(sleeper.durations.count == 1)
    }

    @Test func aQuarantinedInsightsFeatureNeverScans() async throws {
        let scanner = ScheduleCountingScanner()
        let store = try makeStore(scanner: scanner, isEnabled: true)
        let coordinator = makeCoordinator(store, supervisor: makeSupervisor(failedStarts: 3, during: .insights))
        coordinator.start()
        await settle()
        #expect(scanner.scanCount == 0)
        #expect(sleeper.durations.isEmpty)
    }
}
