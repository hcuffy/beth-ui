import Foundation
import Synchronization

@testable import BethCore

final class RecordingInsightFileSystem: InsightFileSystem {
    private let recorded = Mutex<[String]>([])
    private let base = RealInsightFileSystem()

    var calls: [String] { recorded.withLock { $0 } }

    func entryNames(inDirectory path: String) -> [String] {
        recorded.withLock { $0.append("list:" + path) }
        return base.entryNames(inDirectory: path)
    }

    func isDirectory(at path: String) -> Bool {
        recorded.withLock { $0.append("isDirectory:" + path) }
        return base.isDirectory(at: path)
    }

    func modificationDate(at path: String) -> Date? {
        recorded.withLock { $0.append("modified:" + path) }
        return base.modificationDate(at: path)
    }

    func fileSize(at path: String) -> Int? {
        recorded.withLock { $0.append("size:" + path) }
        return base.fileSize(at: path)
    }

    func readFile(at path: String, maximumBytes: Int) -> Data? {
        recorded.withLock { $0.append("read:" + path) }
        return base.readFile(at: path, maximumBytes: maximumBytes)
    }

    func resolvedPath(of path: String) -> String {
        base.resolvedPath(of: path)
    }
}

struct InsightFixtureHome {
    let path: String
    let now = Date()

    init() {
        path = NSTemporaryDirectory() + "beth-insight-home-\(UUID().uuidString)"
    }

    var projectsFolder: String { path + "/.claude/projects/-Users-example-app" }

    func remove() {
        try? FileManager.default.removeItem(atPath: path)
    }

    func addSkill(name: String, description: String = "", daysOld: Double = 0) throws {
        let directory = path + "/.claude/skills/" + name
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let text = "---\nname: \(name)\ndescription: \(description)\n---\nBody\n"
        try text.write(toFile: directory + "/SKILL.md", atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: hoursAgo(daysOld * 24)], ofItemAtPath: directory + "/SKILL.md")
    }

    func addSession(id: String = UUID().uuidString, lines: [String]) throws {
        try FileManager.default.createDirectory(atPath: projectsFolder, withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + "\n").write(toFile: projectsFolder + "/\(id).jsonl", atomically: true, encoding: .utf8)
    }

    func hoursAgo(_ hours: Double) -> Date { now - hours * 3600 }
}

enum InsightLine {
    static func json(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func stamp(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    static func prompt(_ text: String, at date: Date) -> String {
        json(["type": "user", "timestamp": stamp(date), "message": ["role": "user", "content": text]])
    }

    static func toolUse(name: String, id: String, input: [String: Any], at date: Date) -> String {
        let block: [String: Any] = ["type": "tool_use", "id": id, "name": name, "input": input]
        return json(["type": "assistant", "timestamp": stamp(date), "message": ["content": [block]]])
    }

    static func result(id: String, text: String, isError: Bool, at date: Date) -> String {
        let block: [String: Any] = ["type": "tool_result", "tool_use_id": id, "is_error": isError, "content": text]
        return json(["type": "user", "timestamp": stamp(date), "message": ["content": [block]]])
    }

    static func failedCommand(_ command: String, output: String, at date: Date) -> [String] {
        let id = "tool-\(UUID().uuidString)"
        return [
            toolUse(name: "Bash", id: id, input: ["command": command], at: date),
            result(id: id, text: output, isError: true, at: date),
        ]
    }

    static func skillUse(_ name: String, at date: Date) -> String {
        toolUse(name: "Skill", id: "skill-\(UUID().uuidString)", input: ["skill": name], at: date)
    }
}

func makeInsightRequest(
    sessions: Bool = true, skills: Bool = true, tracked: Set<String> = []
) -> InsightScanRequest {
    InsightScanRequest(
        roots: [], sources: InsightSourceSelection(skills: skills, sessions: sessions, git: false, apps: false), trackedSignalKeys: tracked)
}
