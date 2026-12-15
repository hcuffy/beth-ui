import Foundation

struct InboxTriageDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var records: [String: InboxTriageRecord]
    var knownIssues: [String: Date]?
    var baselinedSources: [String]?
    var seen: [String: InboxSeenRecord]?
}

public struct InboxMemory: Equatable, Sendable {
    public var records: [String: InboxTriageRecord]
    public var knownIssues: [String: Date]
    public var baselinedSources: Set<String>
    public var seen: [String: InboxSeenRecord] = [:]

    public static let empty = InboxMemory(records: [:], knownIssues: [:], baselinedSources: [])

    public init(records: [String: InboxTriageRecord], knownIssues: [String: Date], baselinedSources: Set<String>) {
        self.records = records
        self.knownIssues = knownIssues
        self.baselinedSources = baselinedSources
    }

    public func pruned(now: Date) -> InboxMemory {
        let cutoff = now.addingTimeInterval(-InboxTriageStorage.retention)
        var kept = InboxMemory(
            records: InboxTriageStorage.pruned(records, now: now), knownIssues: knownIssues.filter { $0.value >= cutoff },
            baselinedSources: baselinedSources)
        kept.seen = seen.filter { $0.value.recordedAt >= cutoff }
        return kept
    }
}

public struct InboxTriageStorage: Sendable {
    public static let retention: TimeInterval = 30 * 24 * 60 * 60

    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.inboxTriage
    }

    public static func pruned(_ records: [String: InboxTriageRecord], now: Date) -> [String: InboxTriageRecord] {
        let cutoff = now.addingTimeInterval(-retention)
        return records.filter { $0.value.recordedAt >= cutoff }
    }

    public func load(now: Date) -> InboxMemory {
        guard let data = FileManager.default.contents(atPath: filePath) else { return .empty }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(InboxTriageDocument.self, from: data), document.version <= InboxTriageDocument.currentVersion else {
            return .empty
        }
        var memory = InboxMemory(
            records: document.records, knownIssues: document.knownIssues ?? [:], baselinedSources: Set(document.baselinedSources ?? []))
        memory.seen = document.seen ?? [:]
        return memory.pruned(now: now)
    }

    public func save(_ memory: InboxMemory, now: Date) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let kept = memory.pruned(now: now)
        let document = InboxTriageDocument(
            version: InboxTriageDocument.currentVersion, records: kept.records, knownIssues: kept.knownIssues,
            baselinedSources: kept.baselinedSources.sorted(), seen: kept.seen)
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
