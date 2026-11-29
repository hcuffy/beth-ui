import Foundation

struct TaskSeenDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var seen: [String: Date]
}

public struct TaskSeenStorage: Sendable {
    public static let retention: TimeInterval = 30 * 24 * 60 * 60

    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.taskSeen
    }

    public static func pruned(_ seen: [String: Date], now: Date) -> [String: Date] {
        let cutoff = now.addingTimeInterval(-retention)
        return seen.filter { $0.value >= cutoff }
    }

    public func load(now: Date) -> [String: Date] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(TaskSeenDocument.self, from: data), document.version <= TaskSeenDocument.currentVersion else {
            return [:]
        }
        return Self.pruned(document.seen, now: now)
    }

    public func save(_ seen: [String: Date], now: Date) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = TaskSeenDocument(version: TaskSeenDocument.currentVersion, seen: Self.pruned(seen, now: now))
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
