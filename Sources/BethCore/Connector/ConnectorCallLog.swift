import Foundation
import Observation

public enum ConnectorCallOutcome: String, Codable, CaseIterable, Sendable {
    case allowed
    case rejectedAuth = "rejected-auth"
    case rejectedOrigin = "rejected-origin"
    case rateLimited = "rate-limited"
    case rejectedByUser = "rejected-by-user"
    case timedOut = "timed-out"
    case notShown = "not-shown"
    case error
}

public struct ConnectorLogEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var time: Date
    public var tool: String
    public var outcome: ConnectorCallOutcome
    public var count: Int?

    public init(id: UUID = UUID(), time: Date, tool: String, outcome: ConnectorCallOutcome, count: Int? = nil) {
        self.id = id
        self.time = time
        self.tool = tool
        self.outcome = outcome
        self.count = count
    }
}

struct ConnectorLogDocument: Codable {
    static let currentVersion = 1

    var version: Int
    var entries: [ConnectorLogEntry]
}

public struct ConnectorCallLogStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.connectorLog
    }

    public func load() -> [ConnectorLogEntry] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(ConnectorLogDocument.self, from: data), document.version <= ConnectorLogDocument.currentVersion
        else {
            return []
        }
        return Array(document.entries.suffix(ConnectorLimits.maximumLogEntries))
    }

    public func save(_ entries: [ConnectorLogEntry]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = ConnectorLogDocument(
            version: ConnectorLogDocument.currentVersion, entries: Array(entries.suffix(ConnectorLimits.maximumLogEntries)))
        let data = try encoder.encode(document)
        let manager = FileManager.default
        try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory)
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}

actor ConnectorLogWriter {
    private let storage: ConnectorCallLogStorage
    private var lastSequence = 0

    init(storage: ConnectorCallLogStorage) {
        self.storage = storage
    }

    func write(_ entries: [ConnectorLogEntry], sequence: Int) {
        guard sequence > lastSequence else { return }
        lastSequence = sequence
        try? storage.save(entries)
    }
}

@MainActor
@Observable
public final class ConnectorCallLog {
    public private(set) var entries: [ConnectorLogEntry] = []

    @ObservationIgnored private let writer: ConnectorLogWriter
    @ObservationIgnored private let now: @MainActor () -> Date
    @ObservationIgnored private let saveInterval: Duration
    @ObservationIgnored private var pendingRejections: [ConnectorCallOutcome: Int] = [:]
    @ObservationIgnored private var hasUnsavedChanges = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var sequence = 0
    @ObservationIgnored private let storage: ConnectorCallLogStorage
    @ObservationIgnored private var isLoaded = false

    public init(
        storage: ConnectorCallLogStorage = ConnectorCallLogStorage(), saveInterval: Duration = .seconds(2),
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        writer = ConnectorLogWriter(storage: storage)
        self.now = now
        self.saveInterval = saveInterval
        self.storage = storage
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        entries = storage.load()
    }

    public func record(tool: String, outcome: ConnectorCallOutcome) {
        load()
        if Self.coalescedOutcomes.contains(outcome) {
            pendingRejections[outcome, default: 0] += 1
        } else {
            entries.append(ConnectorLogEntry(time: now(), tool: tool, outcome: outcome))
            trim()
            hasUnsavedChanges = true
        }
        scheduleSave()
    }

    public func clear() {
        load()
        entries = []
        pendingRejections = [:]
        hasUnsavedChanges = true
        scheduleSave()
    }

    public func flush() async {
        saveTask?.cancel()
        saveTask = nil
        await persist()
    }

    private static let coalescedOutcomes: Set<ConnectorCallOutcome> = [.rejectedAuth, .rejectedOrigin, .rateLimited]

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self, saveInterval] in
            try? await Task.sleep(for: saveInterval)
            guard !Task.isCancelled, let self else { return }
            self.saveTask = nil
            await self.persist()
        }
    }

    private func persist() async {
        mergePendingRejections()
        guard hasUnsavedChanges else { return }
        hasUnsavedChanges = false
        sequence += 1
        await writer.write(entries, sequence: sequence)
    }

    private func mergePendingRejections() {
        guard !pendingRejections.isEmpty else { return }
        let time = now()
        for outcome in ConnectorCallOutcome.allCases {
            guard let count = pendingRejections[outcome] else { continue }
            if let last = entries.last, last.outcome == outcome, last.tool == "-" {
                entries[entries.count - 1].count = (last.count ?? 1) + count
                entries[entries.count - 1].time = time
            } else {
                entries.append(ConnectorLogEntry(time: time, tool: "-", outcome: outcome, count: count))
            }
        }
        pendingRejections = [:]
        trim()
        hasUnsavedChanges = true
    }

    private func trim() {
        if entries.count > ConnectorLimits.maximumLogEntries { entries.removeFirst(entries.count - ConnectorLimits.maximumLogEntries) }
    }
}
