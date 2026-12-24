import Foundation
import Testing

@testable import BethCore

struct LocalTaskOriginTests {
    private let oldFormat = """
        {"version": 1, "tasks": [{"id": "a", "title": "Old", "note": "n", "createdAt": "2026-01-01T00:00:00Z", "origin": "grokBot"}]}
        """

    private func decode(_ text: String) throws -> LocalTaskDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LocalTaskDocument.self, from: Data(text.utf8))
    }

    @Test func oldLegacyOriginDecodesToTheGenericOrigin() throws {
        let task = try #require(decode(oldFormat).tasks.first)
        #expect(task.origin == .remoteConnector)
        #expect(task.origin.title == "Remote connector")
        #expect(task.title == "Old")
    }

    @Test func oldFileLoadsThroughStorage() throws {
        let directory = NSTemporaryDirectory() + "beth-origin-\(UUID().uuidString)"
        let paths = BethSupportPaths(directory: directory)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try Data(oldFormat.utf8).write(to: URL(fileURLWithPath: paths.localTasks))
        let loaded = try LocalTaskStorage(paths: paths).load()
        #expect(loaded.map(\.id) == ["a"])
        #expect(loaded.first?.origin == .remoteConnector)
    }

    @Test func unknownOriginValueDecodesToTheGenericOrigin() throws {
        let text = oldFormat.replacingOccurrences(of: "grokBot", with: "somethingElse")
        #expect(try decode(text).tasks.first?.origin == .remoteConnector)
    }

    @Test func originRoundTripsWithAndWithoutClientName() throws {
        let tasks = [
            LocalTask(id: "a", title: "A", note: nil, createdAt: Date(timeIntervalSince1970: 0), origin: .remoteConnector),
            LocalTask(
                id: "b", title: "B", note: nil, createdAt: Date(timeIntervalSince1970: 0), origin: LocalTaskOrigin(clientName: "Example Client")),
        ]
        let encoder = JSONEncoder()
        let data = try encoder.encode(LocalTaskDocument(version: 1, tasks: tasks))
        let decoded = try JSONDecoder().decode(LocalTaskDocument.self, from: data)
        #expect(decoded.tasks == tasks)
        #expect(decoded.tasks[1].origin.clientName == "Example Client")
    }

    @Test func titleShowsClientNameOrFallsBack() {
        #expect(LocalTaskOrigin.remoteConnector.title == "Remote connector")
        #expect(LocalTaskOrigin(clientName: "Example Client").title == "Remote connector (Example Client)")
        #expect(LocalTaskOrigin(clientName: "  \n ").title == "Remote connector")
    }

    @Test func clientNameIsSanitisedAndCapped() {
        #expect(LocalTaskOrigin(clientName: "Bad\u{1B}[31m\nName\u{202E}").clientName == "Bad[31m Name")
        let long = LocalTaskOrigin(clientName: String(repeating: "x", count: 500))
        #expect(long.clientName?.count == LocalTaskOrigin.clientNameLimit)
        #expect(LocalTaskOrigin(clientName: nil).clientName == nil)
        #expect(LocalTaskOrigin(clientName: "\u{200B}\u{7}").clientName == nil)
    }

    @Test func decodingSanitisesAStoredClientName() throws {
        let text = oldFormat.replacingOccurrences(of: "\"grokBot\"", with: "{\"kind\": \"remoteConnector\", \"clientName\": \"A\\u001bB\"}")
        #expect(try decode(text).tasks.first?.origin.clientName == "AB")
    }
}
