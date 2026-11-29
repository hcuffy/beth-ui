import Foundation

struct InsightDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var insights: [Insight]
    var skippedProtectedCount: Int
    var skippedRepositoryCount: Int?
}

public enum InsightStorageError: Error, Equatable, Sendable {
    case unreadableFile
    case unsupportedVersion(Int)
    case writeFailed(String)

    public var message: String {
        switch self {
        case .unreadableFile: "insights.json could not be read. Beth left it untouched, so results are not saved."
        case .unsupportedVersion(let version):
            "insights.json was written by a newer Beth (version \(version)). Beth left it untouched, so results are not saved."
        case .writeFailed(let reason): reason
        }
    }
}

public struct InsightStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.insights
    }

    func load() throws(InsightStorageError) -> InsightDocument? {
        guard FileManager.default.fileExists(atPath: filePath) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = FileManager.default.contents(atPath: filePath), let document = try? decoder.decode(InsightDocument.self, from: data) else {
            throw .unreadableFile
        }
        guard document.version <= InsightDocument.currentVersion else { throw .unsupportedVersion(document.version) }
        return document
    }

    func save(_ document: InsightDocument) throws(InsightStorageError) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manager = FileManager.default
        let temporaryPath = filePath + ".tmp"
        do {
            let data = try encoder.encode(document)
            if !manager.fileExists(atPath: directory) {
                try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            }
            try? manager.removeItem(atPath: temporaryPath)
            guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw InsightStorageError.writeFailed("Could not create the temporary file.")
            }
            guard rename(temporaryPath, filePath) == 0 else {
                throw InsightStorageError.writeFailed(String(cString: strerror(errno)))
            }
        } catch let error as InsightStorageError {
            try? manager.removeItem(atPath: temporaryPath)
            throw error
        } catch {
            try? manager.removeItem(atPath: temporaryPath)
            throw .writeFailed("\(error)")
        }
    }

    public func deleteAll() {
        try? FileManager.default.removeItem(atPath: filePath)
        try? FileManager.default.removeItem(atPath: filePath + ".tmp")
    }
}
