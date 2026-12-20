import Foundation

enum InsightCursorSessionParser {
    static let maximumPromptLength = 600

    static func parse(data: Data, input: InsightSessionParseInput) -> InsightParsedSession {
        var events: [InsightSessionEvent] = []
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                (object["role"] as? String) == "user",
                let blocks = (object["message"] as? [String: Any])?["content"] as? [[String: Any]]
            else { continue }
            let text = blocks.compactMap { block -> String? in
                (block["type"] as? String) == "text" ? block["text"] as? String : nil
            }.joined(separator: "\n")
            guard let prompt = cleaned(text) else { continue }
            events.append(InsightSessionEvent(date: input.fallbackDate, kind: .prompt(prompt)))
        }
        return InsightParsedSession(id: input.id, events: events, tool: .cursor)
    }

    private static func cleaned(_ text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = value.firstMatch(of: /(?s)<user_query>(.*?)<\/user_query>/) { value = String(match.output.1) }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !TranscriptText.isNoise(value) else { return nil }
        return String(value.prefix(maximumPromptLength))
    }
}
