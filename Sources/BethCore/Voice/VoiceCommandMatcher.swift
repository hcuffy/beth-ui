import Foundation

public enum VoiceCommandDecision: Equatable, Sendable {
    case run(PaletteItem)
    case palette(query: String, selectedId: String?)
}

public enum VoiceCommandMatcher {
    private static let fillers: Set<String> = ["please", "the", "a", "an"]
    private static let greetings: [[String]] = [["hey", "beth"], ["beth"]]
    private static let sectionVerbs: Set<String> = ["open", "show"]
    private static let confirmIds: Set<String> = ["action:close-tab", "action:dock-icon", "action:voice"]
    private static let confirmPrefixes = ["project-claude:"]
    private static let navigationPrefix = "Go to "

    public static func decide(_ transcript: String, items: [PaletteItem], language: SpeechLanguage = .english) -> VoiceCommandDecision {
        let cleaned = ControlCharacterSanitizer.singleLine(transcript).trimmingCharacters(in: .whitespacesAndNewlines)
        let sectionNames = items.filter { $0.group == .navigation && $0.title.hasPrefix(navigationPrefix) }
            .map { String($0.title.dropFirst(navigationPrefix.count)) }
        let query = normalized(cleaned, sectionNames: sectionNames, language: language)
        guard !query.isEmpty, let best = PaletteMatcher.bestMatch(items, query: query) else {
            return .palette(query: cleaned, selectedId: nil)
        }
        return runsDirectly(best) ? .run(best) : .palette(query: query, selectedId: best.id)
    }

    static func normalized(_ transcript: String, sectionNames: [String], language: SpeechLanguage = .english) -> String {
        let folded = PaletteMatcher.normalized(transcript).lowercased()
        let spaced = String(folded.map { ".,!?;:".contains($0) ? " " : $0 })
        var words = spaced.split(whereSeparator: \.isWhitespace).map(String.init)
        if language.languageCode == SpeechLanguage.german.languageCode { words = VoiceGermanWords.translate(words) }
        if let greeting = greetings.first(where: { words.starts(with: $0) }) { words.removeFirst(greeting.count) }
        words.removeAll { fillers.contains($0) }
        let sections = Set(sectionNames.map { PaletteMatcher.normalized($0).lowercased() })
        if let verb = words.first, sectionVerbs.contains(verb), sections.contains(words.dropFirst().joined(separator: " ")) {
            words.replaceSubrange(0..<1, with: ["go", "to"])
        }
        return words.joined(separator: " ")
    }

    static func runsDirectly(_ item: PaletteItem) -> Bool {
        guard item.group != .ask, !confirmIds.contains(item.id) else { return false }
        return !confirmPrefixes.contains { item.id.hasPrefix($0) }
    }
}
