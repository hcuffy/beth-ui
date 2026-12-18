import Foundation

public enum TranscriptMessageReader {
    public static let maximumMessageLength = 20_000
    private static let markers = ["\"user\"", "\"assistant\""].map { Data($0.utf8) }

    public static func message(from line: Data) -> TranscriptMessage? {
        guard markers.contains(where: { line.range(of: $0) != nil }) else { return nil }
        guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let type = object["type"] as? String,
            (object["isSidechain"] as? Bool) != true
        else { return nil }
        let text: String
        let role: TranscriptMessageRole
        switch type {
        case "user":
            guard (object["isMeta"] as? Bool) != true else { return nil }
            text = userText(object)
            role = .user
        case "assistant":
            text = assistantText(object)
            role = .assistant
        default:
            return nil
        }
        guard !TranscriptText.isNoise(text) else { return nil }
        return TranscriptMessage(role: role, text: String(text.prefix(maximumMessageLength)))
    }

    private static func userText(_ object: [String: Any]) -> String {
        let content = (object["message"] as? [String: Any])?["content"]
        if let blocks = content as? [[String: Any]], blocks.contains(where: { ($0["type"] as? String) == "tool_result" }) { return "" }
        return TranscriptText.cleanCommand(TranscriptText.userText(content)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func assistantText(_ object: [String: Any]) -> String {
        let blocks = ((object["message"] as? [String: Any])?["content"] as? [[String: Any]]) ?? []
        return blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum TranscriptConversationReader {
    public static func read(path: String) -> [TranscriptMessage]? {
        var messages: [TranscriptMessage] = []
        let consumed = TranscriptLineScanner.scan(path: path, from: 0) { line in
            if let message = TranscriptMessageReader.message(from: line) { messages.append(message) }
        }
        return consumed == nil ? nil : messages
    }
}
