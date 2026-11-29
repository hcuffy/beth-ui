import Foundation

public struct SlackSeenEntry: Codable, Equatable, Sendable {
    public var timestamp: String
    public var recordedAt: Date

    public init(timestamp: String, recordedAt: Date) {
        self.timestamp = timestamp
        self.recordedAt = recordedAt
    }
}

struct SlackSeenDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var channels: [String: SlackSeenEntry]
}

public struct SlackSeenStorage: Sendable {
    public static let retention: TimeInterval = 14 * 24 * 60 * 60

    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.slackSeen
    }

    public static func pruned(_ seen: [String: SlackSeenEntry], now: Date) -> [String: SlackSeenEntry] {
        let cutoff = now.addingTimeInterval(-retention)
        return seen.filter { $0.value.recordedAt >= cutoff }
    }

    public func load(now: Date) -> [String: SlackSeenEntry] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(SlackSeenDocument.self, from: data), document.version <= SlackSeenDocument.currentVersion else {
            return [:]
        }
        return Self.pruned(document.channels, now: now)
    }

    public func save(_ seen: [String: SlackSeenEntry], now: Date) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = SlackSeenDocument(version: SlackSeenDocument.currentVersion, channels: Self.pruned(seen, now: now))
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
