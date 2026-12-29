import Foundation

struct McpWidgetsDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var widgets: [McpWidget]
}

public enum McpWidgetsStorageError: Error, Equatable, Sendable {
    case unreadableFile
    case unsupportedVersion(Int)
    case writeFailed(String)

    public var message: String {
        switch self {
        case .unreadableFile:
            "mcp-widgets.json could not be read, so pinned widgets are hidden. Beth left it untouched and pinning is turned off."
        case .unsupportedVersion(let version):
            "mcp-widgets.json is from a newer Beth (version \(version)), so pinned widgets are hidden. Beth left it untouched."
        case .writeFailed(let reason): reason
        }
    }
}

public struct McpWidgetsStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.mcpWidgets
    }

    public func load() throws(McpWidgetsStorageError) -> [McpWidget] {
        guard FileManager.default.fileExists(atPath: filePath) else { return [] }
        guard let data = FileManager.default.contents(atPath: filePath),
            let document = try? JSONDecoder().decode(McpWidgetsDocument.self, from: data)
        else { throw .unreadableFile }
        guard document.version <= McpWidgetsDocument.currentVersion else { throw .unsupportedVersion(document.version) }
        return document.widgets
    }

    public func save(_ widgets: [McpWidget]) throws(McpWidgetsStorageError) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data: Data
        do {
            data = try encoder.encode(McpWidgetsDocument(version: McpWidgetsDocument.currentVersion, widgets: widgets))
        } catch {
            throw .writeFailed("\(error)")
        }
        let manager = FileManager.default
        let temporaryPath = filePath + ".tmp"
        do {
            if !manager.fileExists(atPath: directory) {
                try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            }
            try? manager.removeItem(atPath: temporaryPath)
            guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw McpWidgetsStorageError.writeFailed("Could not create the temporary file.")
            }
            guard rename(temporaryPath, filePath) == 0 else {
                throw McpWidgetsStorageError.writeFailed(String(cString: strerror(errno)))
            }
        } catch let error as McpWidgetsStorageError {
            try? manager.removeItem(atPath: temporaryPath)
            throw error
        } catch {
            try? manager.removeItem(atPath: temporaryPath)
            throw .writeFailed("\(error)")
        }
    }
}
