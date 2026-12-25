import Foundation

public enum VoiceGrammarResult: Equatable, Sendable {
    case action(VoiceAction)
    case paletteItem(PaletteItem)
    case noMatch
}

public enum VoiceGrammar {
    private static let fillers: Set<String> = ["please", "the", "a", "an"]
    static let greetings: [[String]] = [["hey", "beth"], ["beth"]]

    public static func control(_ transcript: String, language: SpeechLanguage = .english) -> VoiceAction? {
        guard let action = phrase(spoken(transcript), language: language), VoiceGrammarPhrases.controlActions.contains(action) else {
            return nil
        }
        return action
    }

    public static func parse(_ transcript: String, items: [PaletteItem], language: SpeechLanguage = .english) -> VoiceGrammarResult {
        let words = spoken(transcript)
        if let action = phrase(words, language: language) { return .action(action) }
        if let action = VoiceArgumentGrammar.parse(transcript, language: language) { return .action(action) }
        let candidates = Set(variants(words, language: language).map { $0.joined(separator: " ") })
        let matches = items.filter { item in
            item.group != .ask && PaletteVoicePolicy.risk(forItemId: item.id) != nil
                && candidates.contains(Self.words(item.title).joined(separator: " "))
        }
        guard matches.count == 1, let match = matches.first else { return .noMatch }
        return .paletteItem(match)
    }

    private static func phrase(_ words: [String], language: SpeechLanguage) -> VoiceAction? {
        if isGerman(language), let action = VoiceGrammarPhrases.german[VoiceGermanWords.withoutArticles(words).joined(separator: " ")] {
            return action
        }
        return variants(words, language: language).lazy.compactMap { VoiceGrammarPhrases.english[$0.joined(separator: " ")] }.first
    }

    private static func variants(_ words: [String], language: SpeechLanguage) -> [[String]] {
        isGerman(language) ? [words, VoiceGermanWords.translate(words)] : [words]
    }

    static func isGerman(_ language: SpeechLanguage) -> Bool {
        language.languageCode == SpeechLanguage.german.languageCode
    }

    private static func spoken(_ transcript: String) -> [String] {
        var result = words(ControlCharacterSanitizer.singleLine(transcript))
        if let greeting = greetings.first(where: { result.starts(with: $0) }) { result.removeFirst(greeting.count) }
        return result
    }

    static func words(_ text: String) -> [String] {
        let folded = PaletteMatcher.normalized(text).lowercased()
        let spaced = String(folded.map { $0.isLetter || $0.isNumber ? $0 : " " })
        return spaced.split(whereSeparator: \.isWhitespace).map(String.init).filter { !fillers.contains($0) }
    }
}
