import Foundation

enum VoiceArgumentGrammar {
    private struct Command {
        let prefix: [String]
        let action: @Sendable (String) -> VoiceAction?
    }

    private static let articles: Set<String> = ["the", "a", "an"]

    private static let english: [Command] =
        commands(["filter for", "filter by", "filter"]) { .setFilter($0) }
        + commands(["add task"]) { .addTask(title: $0) }
        + commands(["start timer for", "start timer"]) { .startTimer(note: $0) }
        + commands(["type"]) { .typeText($0) }
        + commands(["select item", "select", "item", "number", "row"]) { row($0, language: .english) }

    private static let german: [Command] =
        commands(["filtern nach", "filtere nach", "filter nach"]) { .setFilter($0) }
        + commands(["neue aufgabe", "aufgabe hinzufugen", "aufgabe anlegen"]) { .addTask(title: $0) }
        + commands(["starte timer fur", "starte timer", "timer starten", "starte zeiterfassung", "zeiterfassung starten"]) {
            .startTimer(note: $0)
        }
        + commands(["tippe", "tipp"]) { .typeText($0) }
        + commands(["eintrag", "nummer", "zeile", "wahle"]) { row($0, language: .german) }

    private static func row(_ argument: String, language: SpeechLanguage) -> VoiceAction? {
        VoiceRows.number(argument, language: language).map { .selectRow($0) }
    }

    static func parse(_ transcript: String, language: SpeechLanguage) -> VoiceAction? {
        let tokens = ControlCharacterSanitizer.singleLine(transcript).split(whereSeparator: \.isWhitespace).map(String.init)
        let words = tokens.map(VoiceGrammar.words)
        let isGerman = VoiceGrammar.isGerman(language)
        let skipped = isGerman ? VoiceGermanWords.dropped : []
        let start = VoiceGrammar.greetings.lazy.compactMap { end(of: $0, in: words[...], skipping: []) }.first ?? 0
        if start < tokens.count, articles.contains(tokens[start].lowercased()) { return nil }
        for command in (isGerman ? german : []) + english {
            guard let index = end(of: command.prefix, in: words[start...], skipping: skipped) else { continue }
            let argument = trimmed(tokens[index...].joined(separator: " "))
            return argument.isEmpty ? nil : command.action(argument)
        }
        return nil
    }

    private static func commands(_ prefixes: [String], action: @escaping @Sendable (String) -> VoiceAction?) -> [Command] {
        prefixes.map { Command(prefix: $0.split(separator: " ").map(String.init), action: action) }
    }

    private static func end(of prefix: [String], in words: ArraySlice<[String]>, skipping: Set<String>) -> Int? {
        var index = words.startIndex
        var remaining = prefix[...]
        while !remaining.isEmpty {
            guard index < words.endIndex else { return nil }
            let found = words[index].filter { !skipping.contains($0) }
            index += 1
            guard remaining.starts(with: found) else { return nil }
            remaining = remaining.dropFirst(found.count)
        }
        return index
    }

    private static func trimmed(_ text: String) -> String {
        var result = Substring(text)
        while let first = result.first, first.isWhitespace || ",:;".contains(first) { result.removeFirst() }
        while let last = result.last, last.isWhitespace || ".,:;!".contains(last) { result.removeLast() }
        return String(result)
    }
}
