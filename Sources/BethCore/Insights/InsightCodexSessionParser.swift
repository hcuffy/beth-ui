import Foundation

struct InsightCodexSessionParser {
    static let maximumPromptLength = 600

    private var events: [InsightSessionEvent] = []
    private var commands: [String: String] = [:]
    private var lastDate: Date

    private init(fallbackDate: Date) {
        lastDate = fallbackDate
    }

    static func parse(data: Data, input: InsightSessionParseInput) -> InsightParsedSession {
        var parser = InsightCodexSessionParser(fallbackDate: input.fallbackDate)
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            parser.consume(object)
        }
        return InsightParsedSession(id: input.id, events: parser.events, tool: .codex)
    }

    private mutating func consume(_ object: [String: Any]) {
        if let stamp = object["timestamp"] as? String, let date = InsightSessionDates.parse(stamp) { lastDate = date }
        guard let payload = object["payload"] as? [String: Any], let payloadType = payload["type"] as? String else { return }
        switch (object["type"] as? String, payloadType) {
        case ("event_msg", "user_message"):
            consumePrompt(payload["message"] as? String)
        case ("response_item", "function_call"):
            guard let id = payload["call_id"] as? String, let command = Self.command(from: payload["arguments"]) else { return }
            commands[id] = command
        case ("response_item", "function_call_output"):
            consumeOutput(payload)
        default:
            break
        }
    }

    private mutating func consumePrompt(_ message: String?) {
        guard let message else { return }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !TranscriptText.isNoise(text) else { return }
        events.append(InsightSessionEvent(date: lastDate, kind: .prompt(String(text.prefix(Self.maximumPromptLength)))))
    }

    private mutating func consumeOutput(_ payload: [String: Any]) {
        guard let id = payload["call_id"] as? String, let command = commands[id], let output = payload["output"] as? String else { return }
        let result = Self.result(from: output)
        guard result.exitCode != 0 else { return }
        if let failure = InsightCommandClassifier.failure(command: command, resultText: result.text) {
            events.append(InsightSessionEvent(date: lastDate, kind: .commandFailure(failure)))
        }
        if let line = InsightErrorLine.first(in: result.text) {
            events.append(InsightSessionEvent(date: lastDate, kind: .errorResult(line)))
        }
    }

    private static func command(from arguments: Any?) -> String? {
        guard let text = arguments as? String, let data = text.data(using: .utf8),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        if let words = object["command"] as? [String] { return words.last { !$0.isEmpty } }
        return object["command"] as? String
    }

    private static func result(from output: String) -> (exitCode: Int, text: String) {
        guard let data = output.data(using: .utf8), let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (0, output)
        }
        let metadata = object["metadata"] as? [String: Any]
        let exitCode = (metadata?["exit_code"] as? Int) ?? 0
        return (exitCode, (object["output"] as? String) ?? output)
    }
}
