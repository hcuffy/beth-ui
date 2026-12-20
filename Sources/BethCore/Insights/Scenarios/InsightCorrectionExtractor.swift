import Foundation

enum InsightCorrectionExtractor {
    static let maximumWords = 6
    static let minimumWords = 2
    static let minimumPreferredWords = 1

    static func ruleWords(from text: String) -> [String]? {
        let cleaned = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let head = String(cleaned.prefix(400))
        if let match = head.firstMatch(of: /(?:don't|do not|dont|never|stop)\s+(\S.*)/) {
            return words(String(match.output.1), marker: "avoid", minimum: minimumWords)
        }
        if let match = head.firstMatch(of: /\buse\s+(.+?)\s+instead\b/) {
            return words(String(match.output.1), marker: "prefer", minimum: minimumPreferredWords)
        }
        if let match = head.firstMatch(of: /\binstead(?:\s+of)?[,:\s]+(?:use\s+)?(\S.*)/) {
            return words(String(match.output.1), marker: "prefer", minimum: minimumPreferredWords)
        }
        if let match = head.firstMatch(of: /^(?:no|nope|wrong|nein)\b[\s,.!:;-]+(\S.*)/) {
            return words(String(match.output.1), marker: "fix", minimum: minimumWords)
        }
        if let match = head.firstMatch(of: /\b(?:i said|not that)\b[\s,.:;-]*(\S.*)/) {
            return words(String(match.output.1), marker: "fix", minimum: minimumWords)
        }
        return nil
    }

    private static func words(_ clause: String, marker: String, minimum: Int) -> [String]? {
        let words = InsightText.normalizedWords(clause, limit: maximumWords)
        guard InsightScenarioWords.tokens(words).count >= minimum else { return nil }
        return [marker] + words
    }
}
