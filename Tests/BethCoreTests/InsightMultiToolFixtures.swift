import Foundation
import SQLite3

@testable import BethCore

extension InsightFixtureHome {
    func addCursorSession(id: String = UUID().uuidString, prompts: [String], modified: Date? = nil, project: String = "Users-example-app") throws {
        let directory = path + "/.cursor/projects/\(project)/agent-transcripts/\(id)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let lines = prompts.map { prompt in
            InsightLine.json([
                "role": "user", "message": ["content": [["type": "text", "text": "<user_query>\n\(prompt)\n</user_query>"]]],
            ])
        }
        let file = directory + "/\(id).jsonl"
        try (lines.joined(separator: "\n") + "\n").write(toFile: file, atomically: true, encoding: .utf8)
        if let modified { try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file) }
    }

    func addCodexSession(id: String = UUID().uuidString, lines: [String], day: String = "2026/12/05") throws {
        let directory = path + "/.codex/sessions/\(day)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + "\n").write(toFile: directory + "/rollout-\(id).jsonl", atomically: true, encoding: .utf8)
    }

    func addT3Messages(_ messages: [(thread: String, text: String, date: Date, createdBy: String)], under base: String? = nil) throws {
        let directory = (base ?? path) + "/.t3/userdata"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        var database: OpaquePointer?
        guard sqlite3_open(directory + "/statev2.sqlite", &database) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        defer { sqlite3_close(database) }
        let create = """
            CREATE TABLE orchestration_v2_projection_messages (
              message_id TEXT PRIMARY KEY, thread_id TEXT NOT NULL, role TEXT NOT NULL, created_at TEXT NOT NULL, payload_json TEXT NOT NULL)
            """
        sqlite3_exec(database, create, nil, nil, nil)
        for (index, message) in messages.enumerated() {
            let payload = InsightLine.json(["text": message.text, "createdBy": message.createdBy])
            let escaped = payload.replacingOccurrences(of: "'", with: "''")
            let insert = """
                INSERT INTO orchestration_v2_projection_messages VALUES ('m\(index)', '\(message.thread)', 'user', '\(InsightLine.stamp(message.date))', '\(escaped)')
                """
            sqlite3_exec(database, insert, nil, nil, nil)
        }
    }
}

enum CodexLine {
    static func prompt(_ text: String, at date: Date) -> String {
        InsightLine.json(["timestamp": InsightLine.stamp(date), "type": "event_msg", "payload": ["type": "user_message", "message": text]])
    }

    static func call(_ command: String, id: String, at date: Date) -> String {
        let arguments = InsightLine.json(["command": ["bash", "-lc", command]])
        return InsightLine.json([
            "timestamp": InsightLine.stamp(date), "type": "response_item",
            "payload": ["type": "function_call", "name": "shell", "call_id": id, "arguments": arguments],
        ])
    }

    static func output(id: String, exitCode: Int, text: String, at date: Date) -> String {
        let body = InsightLine.json(["output": text, "metadata": ["exit_code": exitCode]])
        return InsightLine.json([
            "timestamp": InsightLine.stamp(date), "type": "response_item",
            "payload": ["type": "function_call_output", "call_id": id, "output": body],
        ])
    }
}

func makeScenarioSession(id: String, tool: InsightSessionTool = .claudeCode, prompts: [(String, Date)]) -> InsightParsedSession {
    InsightParsedSession(id: id, events: prompts.map { InsightSessionEvent(date: $0.1, kind: .prompt($0.0)) }, tool: tool)
}

func makeScenarioInput(now: Date, sessions: [InsightParsedSession], tracked: Set<String> = []) -> InsightAnalysisInput {
    InsightAnalysisInput(now: now, skills: nil, sessions: sessions, trackedKeys: tracked)
}
