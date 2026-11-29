import Foundation

struct InsightSessionParseInput {
    var id: String
    var fallbackDate: Date
}

struct InsightSessionParser {
    private static let maximumErrorLength = 200

    private var events: [InsightSessionEvent] = []
    private var commands: [String: String] = [:]
    private var lastDate: Date

    private init(fallbackDate: Date) {
        lastDate = fallbackDate
    }

    static func parse(data: Data, input: InsightSessionParseInput) -> InsightParsedSession {
        var parser = InsightSessionParser(fallbackDate: input.fallbackDate)
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            parser.consume(object)
        }
        return InsightParsedSession(id: input.id, events: parser.events)
    }

    private mutating func consume(_ object: [String: Any]) {
        guard let type = object["type"] as? String, type == "user" || type == "assistant" else { return }
        guard (object["isSidechain"] as? Bool) != true else { return }
        if let stamp = object["timestamp"] as? String, let date = Self.parseDate(stamp) { lastDate = date }
        let content = (object["message"] as? [String: Any])?["content"]
        if type == "assistant" {
            consumeAssistant(content)
        } else if (object["isMeta"] as? Bool) != true {
            consumeUser(content)
        }
    }

    private mutating func consumeAssistant(_ content: Any?) {
        guard let blocks = content as? [[String: Any]] else { return }
        for block in blocks where (block["type"] as? String) == "tool_use" {
            let input = block["input"] as? [String: Any] ?? [:]
            switch block["name"] as? String {
            case "Bash":
                if let id = block["id"] as? String, let command = input["command"] as? String { commands[id] = command }
            case "Skill":
                if let name = (input["skill"] as? String) ?? (input["command"] as? String), !name.isEmpty {
                    events.append(InsightSessionEvent(date: lastDate, kind: .skillToolUse(name)))
                }
            default:
                break
            }
        }
    }

    private mutating func consumeUser(_ content: Any?) {
        if let blocks = content as? [[String: Any]], blocks.contains(where: { ($0["type"] as? String) == "tool_result" }) {
            for block in blocks where (block["type"] as? String) == "tool_result" { consumeResult(block) }
            return
        }
        let text = TranscriptText.cleanCommand(TranscriptText.userText(content)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !TranscriptText.isNoise(text) else { return }
        if let match = text.firstMatch(of: /^\/([A-Za-z][A-Za-z0-9_:.\-]*)(?:\s|$)/) {
            events.append(InsightSessionEvent(date: lastDate, kind: .slashCommand(String(match.output.1))))
        } else {
            events.append(InsightSessionEvent(date: lastDate, kind: .prompt(text)))
        }
    }

    private mutating func consumeResult(_ block: [String: Any]) {
        let text = Self.resultText(block["content"])
        let command = (block["tool_use_id"] as? String).flatMap { commands[$0] }
        let isFlagged = (block["is_error"] as? Bool) == true
        let isFailure = isFlagged || (command != nil && InsightCommandClassifier.hasMakeFailureMarker(text))
        guard isFailure else { return }
        if let command, let failure = InsightCommandClassifier.failure(command: command, resultText: text) {
            events.append(InsightSessionEvent(date: lastDate, kind: .commandFailure(failure)))
        }
        if let line = Self.errorLine(text) {
            events.append(InsightSessionEvent(date: lastDate, kind: .errorResult(line)))
        }
    }

    private static func resultText(_ content: Any?) -> String {
        if let text = content as? String { return text }
        guard let blocks = content as? [[String: Any]] else { return "" }
        return blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    private static func errorLine(_ text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = lines.first(where: { !$0.isEmpty && !$0.hasPrefix("Exit code") }) else { return nil }
        let numberless = first.replacing(/[0-9]+/, with: "N")
        return String(numberless.prefix(maximumErrorLength))
    }

    private static func parseDate(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }
}
