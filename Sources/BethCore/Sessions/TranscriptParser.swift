import Foundation

public struct TranscriptParser: Sendable, Equatable {
    public static let maximumTitleLength = 90
    public static let maximumAssistantTextLength = 400
    private static let markers = ["\"user\"", "\"assistant\"", "\"custom-title\"", "\"ai-title\"", "\"summary\""].map { Data($0.utf8) }

    public private(set) var summary = TranscriptSummary()

    public init() {}

    public mutating func consume(line: Data) {
        let isRelevant = Self.isRelevant(line)
        guard isRelevant || !summary.hasRecords, !line.isEmpty else { return }
        guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else {
            summary.hasDamagedLines = true
            return
        }
        summary.hasRecords = true
        guard isRelevant, let type = object["type"] as? String else { return }
        switch type {
        case "custom-title":
            if let title = object["customTitle"] as? String, !title.isEmpty { summary.customTitle = title }
        case "ai-title":
            if let title = object["aiTitle"] as? String, !title.isEmpty { summary.aiTitle = title }
        case "summary":
            if summary.aiTitle.isEmpty, let title = object["summary"] as? String { summary.aiTitle = title }
        case "user":
            consumeUser(object)
        case "assistant":
            consumeAssistant(object)
        default:
            break
        }
    }

    mutating func markDamaged() {
        summary.hasDamagedLines = true
    }

    private static func isRelevant(_ line: Data) -> Bool {
        markers.contains { line.range(of: $0) != nil }
    }

    private mutating func consumeUser(_ object: [String: Any]) {
        guard (object["isMeta"] as? Bool) != true, (object["isSidechain"] as? Bool) != true else { return }
        if summary.cwd.isEmpty, let cwd = object["cwd"] as? String { summary.cwd = cwd }
        if let branch = object["gitBranch"] as? String, !branch.isEmpty { summary.branch = branch }
        if summary.started == nil, let stamp = object["timestamp"] as? String { summary.started = Self.parseDate(stamp) }
        let content = (object["message"] as? [String: Any])?["content"]
        if let blocks = content as? [[String: Any]], blocks.contains(where: { ($0["type"] as? String) == "tool_result" }) {
            summary.lastActivity = .toolResult
            return
        }
        let text = TranscriptText.cleanCommand(TranscriptText.userText(content))
        guard !TranscriptText.isNoise(text) else { return }
        if summary.firstUserText.isEmpty {
            summary.firstUserText = String(TranscriptText.singleLine(text).prefix(Self.maximumTitleLength))
        }
        summary.lastActivity = .userPrompt
    }

    private mutating func consumeAssistant(_ object: [String: Any]) {
        guard (object["isSidechain"] as? Bool) != true else { return }
        let blocks = ((object["message"] as? [String: Any])?["content"] as? [[String: Any]]) ?? []
        let text = blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            summary.lastAssistantText = TranscriptText.shortened(text, limit: Self.maximumAssistantTextLength)
            summary.lastActivity = .assistantReply
        }
        if blocks.contains(where: { ($0["type"] as? String) == "tool_use" }) {
            summary.lastActivity = .toolPending
        }
    }

    private static func parseDate(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }
}

enum TranscriptText {
    static func userText(_ content: Any?) -> String {
        if let text = content as? String { return text }
        guard let blocks = content as? [[String: Any]] else { return "" }
        return blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    static func isNoise(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.hasPrefix("<local-command") || trimmed.hasPrefix("<system-reminder") || trimmed.hasPrefix("Caveat:")
    }

    static func cleanCommand(_ text: String) -> String {
        guard let name = firstMatch(of: /<command-name>([^<]*)<\/command-name>/, in: text) else { return text }
        let arguments = firstMatch(of: /<command-args>([\s\S]*?)<\/command-args>/, in: text) ?? ""
        return "\(name) \(arguments)".trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func shortened(_ text: String, limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit)) + "…"
    }

    private static func firstMatch(of regex: Regex<(Substring, Substring)>, in text: String) -> String? {
        text.firstMatch(of: regex).map { String($0.output.1) }
    }
}
