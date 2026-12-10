import Foundation

public struct HerdrAgent: Sendable, Equatable {
    public let agent: String
    public let status: AgentStatus
    public let cwd: String
    public let paneId: String
    public let title: String
}

public enum HerdrParser {
    public static func parse(_ output: String) -> [HerdrAgent] {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(output.utf8))) as? [String: Any],
            let result = root["result"] as? [String: Any],
            let agents = result["agents"] as? [[String: Any]]
        else { return [] }
        return agents.compactMap { entry in
            guard let paneId = entry["pane_id"] as? String, HerdrClient.isValidPaneId(paneId),
                let cwd = entry["cwd"] as? String, !cwd.isEmpty
            else { return nil }
            return HerdrAgent(
                agent: entry["agent"] as? String ?? "",
                status: status(for: entry["agent_status"] as? String ?? ""),
                cwd: cwd,
                paneId: paneId,
                title: entry["terminal_title_stripped"] as? String ?? ""
            )
        }
    }

    public static func status(for value: String) -> AgentStatus {
        switch value {
        case "working": .working
        case "blocked": .needsPermission
        case "done": .doneUnseen
        default: .idle
        }
    }
}

public struct HerdrClient: Sendable {
    public static let searchDirectories = [
        "/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin", NSHomeDirectory() + "/.cargo/bin",
    ]

    let executable: String
    let runner: any CommandRunner

    public init(executable: String, runner: any CommandRunner) {
        self.executable = executable
        self.runner = runner
    }

    public static func locate(in directories: [String] = HerdrClient.searchDirectories) -> String? {
        directories.map { $0 + "/herdr" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static func isValidPaneId(_ value: String) -> Bool {
        guard let first = value.first, first != "-", value.count <= 40 else { return false }
        return value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ":_.-".contains($0)) }
    }

    public func agents() async throws -> [HerdrAgent] {
        let result = try await runner.run(CommandRequest(executable: executable, arguments: ["agent", "list"]))
        guard result.exitCode == 0 else { throw CommandRunnerError.launchFailed("herdr exited with \(result.exitCode)") }
        return HerdrParser.parse(result.standardOutput)
    }

    @discardableResult
    public func focus(paneId: String) async -> Bool {
        guard Self.isValidPaneId(paneId) else { return false }
        let result = try? await runner.run(CommandRequest(executable: executable, arguments: ["agent", "focus", paneId]))
        return result?.exitCode == 0
    }

    public static func isValidPrompt(_ text: String) -> Bool {
        guard let first = text.first, first != "-", text.count <= VoiceReplyParser.messageLimit else { return false }
        guard ControlCharacterSanitizer.singleLine(text) == text else { return false }
        return !text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) }
    }

    @discardableResult
    public func prompt(paneId: String, text: String) async -> Bool {
        guard Self.isValidPaneId(paneId), Self.isValidPrompt(text) else { return false }
        let result = try? await runner.run(CommandRequest(executable: executable, arguments: ["agent", "prompt", paneId, text]))
        return result?.exitCode == 0
    }
}

public struct PollInterval: Sendable, Equatable {
    public static let normal: Duration = .seconds(3)
    public static let backoff: Duration = .seconds(30)

    public private(set) var next: Duration = PollInterval.normal

    public init() {}

    public mutating func record(success: Bool) {
        next = success ? Self.normal : Self.backoff
    }
}
