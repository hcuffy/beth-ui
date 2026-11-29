import Foundation
import Synchronization
import Testing

@testable import BethCore

final class CountingInsightScanner: InsightScanning {
    private let counter = Mutex(0)
    private let result: InsightScanResult

    init(result: InsightScanResult = InsightScanResult(insights: [], skippedProtectedCount: 0)) {
        self.result = result
    }

    var callCount: Int { counter.withLock { $0 } }

    func scan(request: InsightScanRequest) async -> InsightScanResult {
        counter.withLock { $0 += 1 }
        return result
    }
}

@MainActor
struct InsightStoreTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func makeSettings() throws -> InsightsSettings {
        let name = "beth.tests.insights.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return InsightsSettings(userDefaults: userDefaults)
    }

    private func makePaths() -> BethSupportPaths {
        BethSupportPaths(directory: NSTemporaryDirectory() + "beth-insight-store-\(UUID().uuidString)")
    }

    private func makeInsight(key: String = "prompt one", count: Int = 9) -> Insight {
        Insight(
            kind: .createSkill, signalKey: key, title: "Create a skill for \(key)",
            evidence: InsightEvidence(count: count, window: DateInterval(start: now - 604_800, end: now), examples: []), createdAt: now)
    }

    private func makeStore(
        settings: InsightsSettings, paths: BethSupportPaths, scanner: any InsightScanning
    ) -> InsightStore {
        InsightStore(settings: settings, storage: InsightStorage(paths: paths), scanner: scanner, clock: { [now] in now })
    }

    @Test func disabledMeansScannerIsNeverCalled() async throws {
        let scanner = CountingInsightScanner()
        let store = makeStore(settings: try makeSettings(), paths: makePaths(), scanner: scanner)
        await store.scanNow()
        await store.scanIfDue()
        #expect(scanner.callCount == 0)
    }

    @Test func enabledScanCallsScannerAndSaves() async throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let settings = try makeSettings()
        let scanner = CountingInsightScanner(result: InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 2))
        let store = makeStore(settings: settings, paths: paths, scanner: scanner)
        store.turnOn()
        await store.scanNow()
        #expect(scanner.callCount == 1)
        #expect(store.insights.count == 1)
        #expect(store.skippedProtectedCount == 2)
        #expect(settings.lastScanDate == now)
        #expect(FileManager.default.fileExists(atPath: paths.insights))
    }

    @Test func turningOffClearsStoreAndDeletesFile() async throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let settings = try makeSettings()
        let scanner = CountingInsightScanner(result: InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 1))
        let store = makeStore(settings: settings, paths: paths, scanner: scanner)
        store.turnOn()
        await store.scanNow()
        store.turnOffAndDeleteData()
        #expect(store.insights.isEmpty)
        #expect(!settings.isEnabled)
        #expect(settings.lastScanDate == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.insights))
        await store.scanNow()
        #expect(scanner.callCount == 1)
    }

    @Test func rescanUpdatesTheSameInsightAndKeepsStatus() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let settings = try makeSettings()
        let store = makeStore(settings: settings, paths: paths, scanner: CountingInsightScanner())
        store.turnOn()
        store.apply(InsightScanResult(insights: [makeInsight(count: 5)], skippedProtectedCount: 0))
        let id = try #require(store.insights.first?.id)
        store.markDone(id: id, countBefore: 5)
        store.apply(InsightScanResult(insights: [makeInsight(count: 7)], skippedProtectedCount: 0))
        #expect(store.insights.count == 1)
        #expect(store.insights[0].evidence.count == 7)
        #expect(store.insights[0].status == .accepted(InsightAcceptance(acceptedAt: now, countBefore: 5)))
    }

    @Test func dismissedStaysDismissedAndUnseenNewOnesDrop() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = makeStore(settings: try makeSettings(), paths: paths, scanner: CountingInsightScanner())
        store.turnOn()
        store.apply(InsightScanResult(insights: [makeInsight(key: "a"), makeInsight(key: "b")], skippedProtectedCount: 0))
        let dismissedId = InsightIdentity.id(kind: .createSkill, signalKey: "a")
        store.dismiss(id: dismissedId)
        store.apply(InsightScanResult(insights: [makeInsight(key: "a")], skippedProtectedCount: 0))
        #expect(store.insights.map(\.id) == [dismissedId])
        #expect(store.insights[0].status == .dismissed)
        #expect(store.sortedInsights.isEmpty)
    }

    @Test func followUpIsDueSevenDaysAfterAcceptance() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = makeStore(settings: try makeSettings(), paths: paths, scanner: CountingInsightScanner())
        store.turnOn()
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0))
        let id = try #require(store.insights.first?.id)
        store.markDone(id: id, countBefore: 9)
        #expect(store.insightsAwaitingFollowUp(now: now + 6 * 86_400).isEmpty)
        #expect(store.insightsAwaitingFollowUp(now: now + 7 * 86_400).count == 1)
        let outcome = InsightOutcome(countBefore: 9, countAfter: 1, window: DateInterval(start: now, duration: 604_800))
        store.recordOutcome(id: id, outcome: outcome)
        #expect(store.insights[0].status == .verified(outcome))
        #expect(outcome.didImprove)
    }

    @Test func newerFileIsLeftUntouchedAndSavingIsOff() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        let text = #"{"version":99,"insights":[],"skippedProtectedCount":0}"#
        try text.write(toFile: paths.insights, atomically: true, encoding: .utf8)
        let store = makeStore(settings: try makeSettings(), paths: paths, scanner: CountingInsightScanner())
        store.turnOn()
        #expect(store.storageMessage != nil)
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0))
        #expect(try String(contentsOfFile: paths.insights, encoding: .utf8) == text)
    }

    @Test func sortsByEstimateThenCount() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = makeStore(settings: try makeSettings(), paths: paths, scanner: CountingInsightScanner())
        store.turnOn()
        var big = makeInsight(key: "big", count: 3)
        big.estimatedMinutesPerWeek = 30
        var none = makeInsight(key: "none", count: 20)
        none.estimatedMinutesPerWeek = nil
        var small = makeInsight(key: "small", count: 9)
        small.estimatedMinutesPerWeek = 5
        store.apply(InsightScanResult(insights: [none, small, big], skippedProtectedCount: 0))
        #expect(store.sortedInsights.map(\.signalKey) == ["big", "small", "none"])
    }
}
