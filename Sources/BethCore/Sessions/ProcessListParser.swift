import Foundation

public struct ClaudeProcess: Sendable, Equatable {
    public let pid: Int
    public let startedAt: Date
    public let resumedSessionId: String?
    public let isFork: Bool
    public var cwd: String?
    public var configPath: String?
    public var arguments = ""
}

public enum ProcessListParser {
    public static func parseProcesses(_ output: String, now: Date) -> [ClaudeProcess] {
        output.split(separator: "\n").compactMap { line in
            guard let match = line.firstMatch(of: /^\s*(\d+)\s+(\S+)\s+(.*)$/), let pid = Int(match.output.1) else { return nil }
            let command = String(match.output.3)
            guard isClaudeCommand(command) else { return nil }
            let elapsed = parseElapsed(String(match.output.2)) ?? 0
            let resumed = command.firstMatch(of: /(?:--resume|-r|--session-id)[ =]([0-9a-fA-F-]{36})/).map { String($0.output.1) }
            return ClaudeProcess(
                pid: pid,
                startedAt: now.addingTimeInterval(-elapsed),
                resumedSessionId: resumed.flatMap { SessionIdentifier.isValid($0) ? $0.lowercased() : nil },
                isFork: command.contains("--fork-session"),
                arguments: command
            )
        }
    }

    public static func isClaudeCommand(_ command: String) -> Bool {
        let executable = command.split(separator: " ").first.map(String.init) ?? ""
        if URL(fileURLWithPath: executable).lastPathComponent == "claude" { return true }
        return command.contains("@anthropic-ai/claude-code/cli.js") || command.contains("@anthropic-ai/claude-code/cli.mjs")
    }

    public static func isHeadlessCommand(_ command: String) -> Bool {
        let tokens = command.split(separator: " ").map(String.init)
        guard let entry = tokens.firstIndex(where: isClaudeEntryPoint) else { return false }
        let arguments = Array(tokens.dropFirst(entry + 1))
        if arguments.starts(with: ["mcp", "serve"]) { return true }
        var previousWasFlag = false
        for argument in arguments {
            if argument == "-p" || argument == "--print" { return true }
            let isFlag = argument.hasPrefix("-")
            guard isFlag || previousWasFlag else { return false }
            previousWasFlag = isFlag
        }
        return false
    }

    private static func isClaudeEntryPoint(_ token: String) -> Bool {
        URL(fileURLWithPath: token).lastPathComponent == "claude" || isClaudeCommand(token)
    }

    public static func parseElapsed(_ text: String) -> TimeInterval? {
        var rest = text
        var days = 0.0
        if let dash = rest.firstIndex(of: "-") {
            guard let value = Double(rest[..<dash]) else { return nil }
            days = value
            rest = String(rest[rest.index(after: dash)...])
        }
        let parts = rest.split(separator: ":").map { Double($0) }
        guard (2...3).contains(parts.count), !parts.contains(where: { $0 == nil }) else { return nil }
        let numbers = parts.compactMap { $0 }
        let seconds = numbers.reduce(0) { $0 * 60 + $1 }
        return days * 86400 + seconds
    }

    public static func parseWorkingDirectories(_ output: String) -> [Int: String] {
        var result: [Int: String] = [:]
        var current: Int?
        for line in output.split(separator: "\n") {
            guard let prefix = line.first else { continue }
            if prefix == "p" {
                current = Int(line.dropFirst())
            } else if prefix == "n", let current {
                result[current] = String(line.dropFirst())
            }
        }
        return result
    }

    public static func parseConfigPath(fromEnvironmentOutput output: String, arguments: String = "") -> String? {
        let environment = environmentPart(of: output, arguments: arguments)
        guard let marker = environment.matches(of: /(?:^|\s)CLAUDE_CONFIG_DIR=/).last else { return nil }
        let line = environment[marker.range.upperBound...].prefix { !$0.isNewline }
        let value = line.firstMatch(of: /\s+[A-Za-z_][A-Za-z0-9_]*=/).map { line[..<$0.range.lowerBound] } ?? line
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmedTrailingSlash(trimmed)
    }

    private static func environmentPart(of output: String, arguments: String) -> Substring {
        let text = output.drop { $0.isWhitespace }
        let prefix = arguments.trimmingCharacters(in: .whitespaces)
        guard !prefix.isEmpty, text.hasPrefix(prefix) else { return text }
        return text.dropFirst(prefix.count)
    }

    static func trimmedTrailingSlash(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
