import Foundation
import Observation

@MainActor
@Observable
public final class InsightStore {
    public private(set) var insights: [Insight] = []
    public private(set) var skippedProtectedCount = 0
    public private(set) var skippedRepositoryCount = 0
    public private(set) var isScanning = false
    public private(set) var occurrences: [String: [Date]] = [:]
    public private(set) var unreadableSources: [String] = []
    public private(set) var storageMessage: String?

    @ObservationIgnored private let settings: InsightsSettings
    @ObservationIgnored private let storage: InsightStorage
    @ObservationIgnored private let scanner: any InsightScanning
    @ObservationIgnored let clock: @Sendable () -> Date
    @ObservationIgnored private var scanTask: Task<InsightScanResult, Never>?
    @ObservationIgnored private var isSavingEnabled = true
    @ObservationIgnored private var scanGeneration = 0

    public init(
        settings: InsightsSettings, storage: InsightStorage, scanner: any InsightScanning, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.settings = settings
        self.storage = storage
        self.scanner = scanner
        self.clock = clock
    }

    public var lastScanDate: Date? { settings.lastScanDate }

    public var isEnabled: Bool { settings.isEnabled }

    public var hasFolders: Bool { !settings.roots.isEmpty }

    public var sortedInsights: [Insight] {
        insights.filter { $0.status != .dismissed }.sorted {
            let left = $0.estimatedMinutesPerWeek ?? -1
            let right = $1.estimatedMinutesPerWeek ?? -1
            return left != right ? left > right : $0.evidence.count > $1.evidence.count
        }
    }

    public func load() {
        guard settings.isEnabled else { return }
        do {
            let document = try storage.load()
            insights = document?.insights ?? []
            skippedProtectedCount = document?.skippedProtectedCount ?? 0
            skippedRepositoryCount = document?.skippedRepositoryCount ?? 0
            isSavingEnabled = true
            storageMessage = nil
        } catch {
            insights = []
            skippedProtectedCount = 0
            skippedRepositoryCount = 0
            isSavingEnabled = false
            storageMessage = error.message
        }
    }

    public func turnOn() {
        settings.isEnabled = true
        load()
    }

    public func turnOffAndDeleteData() {
        scanGeneration += 1
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        settings.isEnabled = false
        settings.lastScanDate = nil
        insights = []
        occurrences = [:]
        unreadableSources = []
        skippedProtectedCount = 0
        skippedRepositoryCount = 0
        isSavingEnabled = true
        storageMessage = nil
        storage.deleteAll()
    }

    public func cancelScan() {
        scanTask?.cancel()
    }

    public func scanNow() async {
        guard settings.isEnabled, !isScanning else { return }
        isScanning = true
        scanGeneration += 1
        let generation = scanGeneration
        InsightPrivacyGuard.apply(settings.privacyConfiguration)
        var request = settings.scanRequest
        request.trackedSignalKeys = trackedSignalKeys
        let task = Task { [scanner] in await scanner.scan(request: request) }
        scanTask = task
        let result = await task.value
        guard generation == scanGeneration else { return }
        isScanning = false
        scanTask = nil
        guard !task.isCancelled, settings.isEnabled else { return }
        apply(result)
    }

    public func scanIfDue() async {
        guard settings.isDue(now: clock()) else { return }
        await scanNow()
    }

    public func apply(_ result: InsightScanResult) {
        let now = clock()
        InsightPrivacyGuard.apply(settings.privacyConfiguration)
        insights = InsightMerger.merge(existing: insights, scanned: result.insights.map { $0.sanitized() }, now: now)
        skippedProtectedCount = result.skippedProtectedCount
        skippedRepositoryCount = result.skippedRepositoryCount
        occurrences = result.occurrences
        unreadableSources = result.unreadableSources
        applyFollowUps(now: now)
        settings.lastScanDate = now
        save()
    }

    public func markDone(id: String, countBefore: Int) {
        update(id: id) { $0.status = .accepted(InsightAcceptance(acceptedAt: clock(), countBefore: countBefore)) }
    }

    public func dismiss(id: String) {
        update(id: id) { $0.status = .dismissed }
    }

    public func recordOutcome(id: String, outcome: InsightOutcome) {
        update(id: id) { $0.status = .verified(outcome) }
    }

    public var trackedSignalKeys: Set<String> {
        Set(
            insights.compactMap { insight in
                guard case .accepted = insight.status else { return nil }
                return insight.signalKey
            })
    }

    public func insightsAwaitingFollowUp(now: Date) -> [Insight] {
        insights.filter {
            guard case .accepted(let acceptance) = $0.status else { return false }
            return now.timeIntervalSince(acceptance.acceptedAt) >= InsightMerger.followUpDelay
        }
    }

    func update(id: String, change: (inout Insight) -> Void) {
        guard let index = insights.firstIndex(where: { $0.id == id }) else { return }
        change(&insights[index])
        save()
    }

    func save() {
        guard isSavingEnabled else { return }
        let document = InsightDocument(
            version: InsightDocument.currentVersion, insights: insights, skippedProtectedCount: skippedProtectedCount,
            skippedRepositoryCount: skippedRepositoryCount)
        do {
            try storage.save(document)
            storageMessage = nil
        } catch {
            storageMessage = error.message
        }
    }
}
