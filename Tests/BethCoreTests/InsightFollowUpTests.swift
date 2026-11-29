import Foundation
import Synchronization
import Testing

@testable import BethCore

final class InsightClockBox: Sendable {
    private let value: Mutex<Date>

    init(_ date: Date) { value = Mutex(date) }

    var now: Date {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

actor InsightScanGate {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private(set) var startedCount = 0

    func wait() async {
        startedCount += 1
        await withCheckedContinuation { continuations.append($0) }
    }

    func releaseFirst() {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume()
    }

    func releaseAll() {
        continuations.forEach { $0.resume() }
        continuations = []
    }
}

struct GatedInsightScanner: InsightScanning {
    let gate: InsightScanGate
    let result: InsightScanResult

    func scan(request: InsightScanRequest) async -> InsightScanResult {
        await gate.wait()
        return result
    }
}

@MainActor
struct InsightFollowUpTests {
    private let start = Date(timeIntervalSince1970: 2_000_000)
    private let day: TimeInterval = 86_400

    private func makeSettings() throws -> InsightsSettings {
        let name = "beth.tests.insights.followup.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return InsightsSettings(userDefaults: userDefaults)
    }

    private func makeInsight(count: Int = 9, windowDays: Double = 7) -> Insight {
        Insight(
            kind: .createSkill, signalKey: "prompt one", title: "Create a skill for prompt one",
            evidence: InsightEvidence(
                count: count, window: DateInterval(start: start - windowDays * day, end: start), examples: []), createdAt: start)
    }

    private func dates(_ count: Int, from base: Date, spacing: TimeInterval = 3600) -> [Date] {
        (0..<count).map { base + Double($0) * spacing }
    }

    private func makeStore(
        paths: BethSupportPaths, clock: InsightClockBox, scanner: any InsightScanning = EmptyInsightScanner()
    ) throws -> InsightStore {
        InsightStore(settings: try makeSettings(), storage: InsightStorage(paths: paths), scanner: scanner, clock: { clock.now })
    }

    private func makePaths() -> BethSupportPaths {
        BethSupportPaths(directory: NSTemporaryDirectory() + "beth-insight-followup-\(UUID().uuidString)")
    }

    @Test func doneRecordsCountBeforeFromOccurrences() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let clock = InsightClockBox(start)
        let store = try makeStore(paths: paths, clock: clock)
        store.turnOn()
        let occurrences = ["prompt one": dates(9, from: start - 6 * day) + dates(4, from: start - 20 * day)]
        store.apply(InsightScanResult(insights: [makeInsight(count: 13)], skippedProtectedCount: 0, occurrences: occurrences))
        let id = try #require(store.insights.first?.id)
        store.markDone(id: id)
        guard case .accepted(let acceptance) = store.insights.first?.status else {
            Issue.record("not accepted")
            return
        }
        #expect(acceptance.countBefore == 9)
        #expect(acceptance.acceptedAt == start)
    }

    @Test func doneFallsBackToEvidenceRateWhenNoOccurrences() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = try makeStore(paths: paths, clock: InsightClockBox(start))
        store.turnOn()
        store.apply(InsightScanResult(insights: [makeInsight(count: 30, windowDays: 30)], skippedProtectedCount: 0))
        let id = try #require(store.insights.first?.id)
        store.markDone(id: id)
        guard case .accepted(let acceptance) = store.insights.first?.status else {
            Issue.record("not accepted")
            return
        }
        #expect(acceptance.countBefore == 7)
    }

    @Test func followUpStoresVerifiedOutcomeAndPersistsIt() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let clock = InsightClockBox(start)
        let store = try makeStore(paths: paths, clock: clock)
        store.turnOn()
        let before = ["prompt one": dates(9, from: start - 6 * day)]
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0, occurrences: before))
        let id = try #require(store.insights.first?.id)
        store.markDone(id: id)
        clock.now = start + 8 * day
        let after = ["prompt one": dates(9, from: start - 6 * day) + [start + 2 * day] + [start + 7.5 * day]]
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0, occurrences: after))
        guard case .verified(let outcome) = store.insights.first?.status else {
            Issue.record("not verified")
            return
        }
        #expect(outcome.countBefore == 9)
        #expect(outcome.countAfter == 1)
        let reloaded = try makeStore(paths: paths, clock: clock)
        reloaded.turnOn()
        guard case .verified(let stored) = reloaded.insights.first?.status else {
            Issue.record("not persisted")
            return
        }
        #expect(stored == outcome)
    }

    @Test func absentKeyStaysAccepted() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let clock = InsightClockBox(start)
        let store = try makeStore(paths: paths, clock: clock)
        store.turnOn()
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0, occurrences: ["prompt one": dates(9, from: start - day)]))
        store.markDone(id: try #require(store.insights.first?.id))
        clock.now = start + 9 * day
        store.apply(InsightScanResult(insights: [], skippedProtectedCount: 0, occurrences: [:]))
        guard case .accepted = store.insights.first?.status else {
            Issue.record("expected accepted")
            return
        }
    }

    @Test func tooEarlyStaysAccepted() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let clock = InsightClockBox(start)
        let store = try makeStore(paths: paths, clock: clock)
        store.turnOn()
        let occurrences = ["prompt one": dates(9, from: start - day)]
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0, occurrences: occurrences))
        store.markDone(id: try #require(store.insights.first?.id))
        clock.now = start + 3 * day
        store.apply(InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 0, occurrences: occurrences))
        guard case .accepted = store.insights.first?.status else {
            Issue.record("expected accepted")
            return
        }
    }

    @Test func outcomeTexts() {
        let window = DateInterval(start: start, duration: 7 * day)
        #expect(InsightFollowUp.outcomeText(InsightOutcome(countBefore: 9, countAfter: 1, window: window)) == "Before 9/week, after 1/week")
        #expect(InsightFollowUp.outcomeText(InsightOutcome(countBefore: 3, countAfter: 3, window: window)) == "No change, consider adjusting.")
        #expect(InsightFollowUp.outcomeText(InsightOutcome(countBefore: 3, countAfter: 5, window: window)) == "No change, consider adjusting.")
    }

    @Test func staleScanAfterTurnOffAndOnDoesNotApplyOrClobber() async throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let gate = InsightScanGate()
        let result = InsightScanResult(insights: [makeInsight()], skippedProtectedCount: 5)
        let store = try makeStore(paths: paths, clock: InsightClockBox(start), scanner: GatedInsightScanner(gate: gate, result: result))
        store.turnOn()
        let stale = Task { await store.scanNow() }
        while await gate.startedCount < 1 { await Task.yield() }
        store.turnOffAndDeleteData()
        store.turnOn()
        let fresh = Task { await store.scanNow() }
        while await gate.startedCount < 2 { await Task.yield() }
        await gate.releaseFirst()
        await stale.value
        #expect(store.isScanning)
        #expect(store.insights.isEmpty)
        await gate.releaseAll()
        await fresh.value
        #expect(!store.isScanning)
        #expect(store.insights.count == 1)
        #expect(store.skippedProtectedCount == 5)
    }
}
