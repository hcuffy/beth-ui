import Foundation

struct LocalTaskDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var tasks: [LocalTask]
}

public struct LocalTaskStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.localTasks
    }

    public func load() -> [LocalTask] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(LocalTaskDocument.self, from: data), document.version <= LocalTaskDocument.currentVersion else {
            return []
        }
        return document.tasks
    }

    public func save(_ tasks: [LocalTask]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(LocalTaskDocument(version: LocalTaskDocument.currentVersion, tasks: tasks))
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
