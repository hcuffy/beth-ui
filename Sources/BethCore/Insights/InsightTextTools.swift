import Foundation

enum InsightText {
    static let stopwords: Set<String> = [
        "a", "an", "and", "are", "as", "at", "be", "by", "for", "from", "has", "in", "is", "it", "of", "on", "or", "that", "the", "this", "to",
        "use", "used", "when", "with", "you", "your", "do", "not", "if", "any", "all", "can", "will",
    ]
    private static let correctionWords: Set<String> = ["no", "wrong", "don't", "stop", "instead", "nein", "nicht"]
    private static let correctionPhrases = [["not", "that"], ["i", "said"]]

    static func normalizedWords(_ text: String, limit: Int = 12) -> [String] {
        let kept = InsightRedactor.hidingSecrets(text).split(whereSeparator: \.isWhitespace).map(String.init).filter { word in
            !word.contains(InsightRedactor.hiddenMarker) && !SecretDetector.isSecretLikeValue(word) && !word.lowercased().hasPrefix("http")
                && !word.contains("/")
        }
        let folded = kept.joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let letters = folded.map { $0.isLetter ? $0 : " " }
        return Array(String(letters).split(separator: " ").map(String.init).prefix(limit))
    }

    static func descriptionTokens(_ text: String) -> Set<String> {
        let letters = text.lowercased().map { $0.isLetter ? $0 : " " }
        return Set(String(letters).split(separator: " ").map(String.init)).subtracting(stopwords).filter { $0.count > 1 }
    }

    static func nameTokens(_ text: String) -> Set<String> {
        Set(text.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == " " || $0 == ":" }).map(String.init))
    }

    static func jaccard(_ left: Set<String>, _ right: Set<String>) -> Double {
        let union = left.union(right).count
        guard union > 0 else { return 0 }
        return Double(left.intersection(right).count) / Double(union)
    }

    static func containsCorrection(_ text: String) -> Bool {
        let cleaned = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let words = cleaned.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        if words.contains(where: { correctionWords.contains($0) }) { return true }
        return correctionPhrases.contains { phrase in
            guard words.count >= phrase.count else { return false }
            return (0...(words.count - phrase.count)).contains { Array(words[$0..<($0 + phrase.count)]) == phrase }
        }
    }

    static func label(_ text: String, limit: Int = 60) -> String {
        String(InsightRedactor.redact(text).prefix(limit))
    }

    static func skillBaseName(_ name: String) -> String {
        let trimmed = name.hasPrefix("/") ? String(name.dropFirst()) : name
        return (trimmed.split(separator: ":").last.map(String.init) ?? trimmed).lowercased()
    }
}
