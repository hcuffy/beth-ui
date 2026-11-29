import BethCore
import Foundation

enum SessionFixtures {
    static let firstId = "11111111-1111-4111-8111-111111111111"
    static let secondId = "22222222-2222-4222-8222-222222222222"
    static let thirdId = "33333333-3333-4333-8333-333333333333"

    static func user(_ text: String, cwd: String = "/work/alpha", branch: String = "main", at stamp: String = "2026-01-02T03:04:05.678Z") -> String {
        object(["type": "user", "cwd": cwd, "gitBranch": branch, "timestamp": stamp, "message": ["role": "user", "content": text]])
    }

    static func toolResult() -> String {
        object(["type": "user", "message": ["role": "user", "content": [["type": "tool_result", "content": "ok"]]]])
    }

    static func assistant(_ text: String) -> String {
        object(["type": "assistant", "message": ["role": "assistant", "content": [["type": "text", "text": text]]]])
    }

    static func toolUse() -> String {
        object(["type": "assistant", "message": ["role": "assistant", "content": [["type": "tool_use", "name": "Bash", "input": [:]]]]])
    }

    static func title(kind: String, _ value: String) -> String {
        switch kind {
        case "custom": object(["type": "custom-title", "customTitle": value])
        case "ai": object(["type": "ai-title", "aiTitle": value])
        default: object(["type": "summary", "summary": value])
        }
    }

    static func object(_ value: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    static func parse(_ lines: [String]) -> TranscriptSummary {
        var parser = TranscriptParser()
        for line in lines { parser.consume(line: Data(line.utf8)) }
        return parser.summary
    }

    static func makeTemporaryDirectory() -> String {
        let path = NSTemporaryDirectory() + "beth-tests-" + UUID().uuidString
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    static func session(
        id: String = firstId, cwd: String = "/work/alpha", modified: Date = Date(timeIntervalSince1970: 1_000_000),
        activity: SessionActivityKind? = nil
    ) -> IndexedSession {
        var summary = TranscriptSummary()
        summary.cwd = cwd
        summary.firstUserText = "Fix the build"
        summary.lastActivity = activity
        let config = ConfigDirectory(path: "/home/.claude", label: "default", isDefault: true)
        return IndexedSession(id: id, config: config, path: "/home/.claude/projects/x/\(id).jsonl", modified: modified, summary: summary)
    }
}
