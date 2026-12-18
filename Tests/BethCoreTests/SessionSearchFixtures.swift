import BethCore
import Foundation

enum SessionSearchFixtures {
    static func transcriptPath(in directory: String, id: String) -> String {
        directory + "/\(id).jsonl"
    }

    static func write(_ lines: [String], to path: String) {
        FileManager.default.createFile(atPath: path, contents: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    static func append(_ lines: [String], to path: String) throws {
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    static func snapshot(id: String = SessionFixtures.firstId, lines: [String], directory: String, isLive: Bool = false) -> SessionSnapshot {
        let path = transcriptPath(in: directory, id: id)
        write(lines, to: path)
        return snapshot(id: id, path: path, summary: SessionFixtures.parse(lines), isLive: isLive)
    }

    static func snapshot(id: String, path: String, summary: TranscriptSummary, isLive: Bool = false) -> SessionSnapshot {
        let config = ConfigDirectory(path: "/home/user/.claude", label: "default", isDefault: true)
        let session = IndexedSession(id: id, config: config, path: path, modified: Date(timeIntervalSince1970: 1_000_000), summary: summary)
        return SessionSnapshot(session: session, status: isLive ? .working : .idle, isLive: isLive, paneId: nil)
    }

    static let conversation = [
        SessionFixtures.user("Fix the build"),
        SessionFixtures.assistant("I changed the zebra parser in Sources/Parser.swift."),
        SessionFixtures.toolUse(),
        SessionFixtures.toolResult(),
        SessionFixtures.user("Also check ticket ABC-123 from Müller"),
        SessionFixtures.assistant("Done. The unicorn test now passes."),
    ]
}
