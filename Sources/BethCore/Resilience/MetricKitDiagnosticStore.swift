import Foundation

public struct MetricKitDiagnosticStore: Sendable {
    static let currentVersion = 1
    static let summaryLimit = 50
    static let maximumFileBytes = 1024 * 1024

    private struct Document: Codable {
        var version: Int
        var summaries: [MetricKitDiagnosticSummary]
    }

    private let url: URL

    public init(url: URL = MetricKitDiagnosticStore.defaultURL) {
        self.url = url
    }

    public static var defaultURL: URL {
        URL(fileURLWithPath: BethSupportPaths().metricKitDiagnostics)
    }

    public func load() -> [MetricKitDiagnosticSummary] {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
        guard let size, size <= Self.maximumFileBytes, let data = FileManager.default.contents(atPath: url.path),
            data.count <= Self.maximumFileBytes,
            let document = try? JSONDecoder().decode(Document.self, from: data),
            document.version <= Self.currentVersion
        else { return [] }
        return document.summaries
    }

    @discardableResult
    public func append(_ summaries: [MetricKitDiagnosticSummary]) -> Bool {
        let known = load()
        let knownIds = Set(known.map(\.id))
        var seen = knownIds
        let added = summaries.filter { seen.insert($0.id).inserted }
        guard !added.isEmpty else { return true }
        let combined = (known + added).sorted { $0.begin < $1.begin }
        return save(Array(combined.suffix(Self.summaryLimit)))
    }

    public func clear() {
        try? FileManager.default.removeItem(at: url)
    }

    private func save(_ summaries: [MetricKitDiagnosticSummary]) -> Bool {
        let manager = FileManager.default
        let temporaryPath = url.path + ".tmp"
        guard let data = try? JSONEncoder().encode(Document(version: Self.currentVersion, summaries: summaries)),
            data.count <= Self.maximumFileBytes
        else { return false }
        try? manager.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? manager.removeItem(atPath: temporaryPath)
        guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]),
            rename(temporaryPath, url.path) == 0
        else {
            try? manager.removeItem(atPath: temporaryPath)
            return false
        }
        return true
    }
}

public actor MetricKitDiagnosticRecorder {
    private let store: MetricKitDiagnosticStore
    private let parser: MetricKitPayloadParser

    public static let shared = MetricKitDiagnosticRecorder()

    public init(store: MetricKitDiagnosticStore = MetricKitDiagnosticStore(), parser: MetricKitPayloadParser = MetricKitPayloadParser()) {
        self.store = store
        self.parser = parser
    }

    @discardableResult
    public func record(payloads: [MetricKitPayload]) -> Int {
        let summaries = payloads.flatMap { parser.summaries(from: $0) }
        guard !summaries.isEmpty else { return 0 }
        store.append(summaries)
        return summaries.count
    }

    public func summaries() -> [MetricKitDiagnosticSummary] {
        store.load()
    }

    public func clear() {
        store.clear()
    }
}
