import Foundation

enum InsightCommandClassifier {
    private static let separators: Set<String> = ["&&", "||", ";", "|"]

    static func failure(command: String, resultText: String) -> InsightCommandFailure? {
        let segments = command.split(whereSeparator: { $0 == "\n" || $0 == ";" }).flatMap { split(String($0)) }
        for words in segments {
            if let index = words.firstIndex(where: { $0 == "make" || $0.hasSuffix("/make") }) {
                let targets = words[(index + 1)...].filter { !$0.hasPrefix("-") && !$0.contains("=") }
                let step = makeTarget(in: resultText) ?? targets.first ?? "build"
                return InsightCommandFailure(words: ["make"] + targets.prefix(2).map(redactedWord), step: redactedWord(step))
            }
            if let index = words.firstIndex(of: "swift"), index + 1 < words.count, ["test", "build"].contains(words[index + 1]) {
                return InsightCommandFailure(words: ["swift", words[index + 1]], step: words[index + 1])
            }
        }
        return nil
    }

    static func hasMakeFailureMarker(_ text: String) -> Bool {
        text.contains("make: ***")
    }

    private static func split(_ line: String) -> [[String]] {
        var groups: [[String]] = [[]]
        for word in line.split(whereSeparator: \.isWhitespace).map(String.init) {
            if separators.contains(word) { groups.append([]) } else { groups[groups.count - 1].append(word) }
        }
        return groups.filter { !$0.isEmpty }
    }

    private static func makeTarget(in text: String) -> String? {
        guard let match = text.firstMatch(of: /make: \*\*\* \[(?:[^\]:]*:\d+:\s*)?([^\]\s]+)\]/) else { return nil }
        return String(match.output.1)
    }

    private static func redactedWord(_ word: String) -> String {
        InsightRedactor.redact(word)
    }
}
