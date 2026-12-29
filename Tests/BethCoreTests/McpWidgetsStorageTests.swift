import Foundation
import Testing

@testable import BethCore

struct McpWidgetsStorageTests {
    private func makeDirectory() -> String {
        NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)/Beth"
    }

    private func sample() -> McpWidget {
        McpWidget(
            serverId: UUID(), toolName: "list_items", arguments: ["limit": .integer(5)], title: "Example: list_items",
            settings: McpWidgetSettings(refreshMinutes: 5, notifiesOnChange: true, placements: [.inbox, .menuBar]))
    }

    @Test func missingFileLoadsEmpty() throws {
        let storage = McpWidgetsStorage(paths: BethSupportPaths(directory: makeDirectory()))
        #expect(try storage.load().isEmpty)
    }

    @Test func roundTripUsesStrictPermissionsAndVersion() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        let storage = McpWidgetsStorage(paths: BethSupportPaths(directory: directory))
        let widget = sample()
        try storage.save([widget])
        #expect(try storage.load() == [widget])
        let directoryMode = try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int
        let fileMode = try FileManager.default.attributesOfItem(atPath: directory + "/mcp-widgets.json")[.posixPermissions] as? Int
        #expect(directoryMode == 0o700)
        #expect(fileMode == 0o600)
        #expect(!FileManager.default.fileExists(atPath: directory + "/mcp-widgets.json.tmp"))
        let text = try String(contentsOfFile: directory + "/mcp-widgets.json", encoding: .utf8)
        #expect(text.contains("\"version\" : 1"))
    }

    @Test func newerVersionIsRefusedAndLeftUntouched() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/mcp-widgets.json"
        let original = "{\"version\": 99, \"widgets\": []}"
        try original.write(toFile: path, atomically: true, encoding: .utf8)
        let storage = McpWidgetsStorage(paths: BethSupportPaths(directory: directory))
        #expect(throws: McpWidgetsStorageError.unsupportedVersion(99)) { try storage.load() }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == original)
    }

    @Test func undecodableFileIsRefused() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "not json".write(toFile: directory + "/mcp-widgets.json", atomically: true, encoding: .utf8)
        let storage = McpWidgetsStorage(paths: BethSupportPaths(directory: directory))
        #expect(throws: McpWidgetsStorageError.unreadableFile) { try storage.load() }
    }
}
