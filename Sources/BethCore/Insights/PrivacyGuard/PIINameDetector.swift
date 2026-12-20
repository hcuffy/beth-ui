import Foundation
import NaturalLanguage

enum PIINameDetector {
    private static let reservedWords: Set<String> = [
        "self", "super", "true", "false", "nil", "null", "none", "undefined", "import", "class", "struct", "enum", "protocol", "extension",
        "func", "function", "let", "var", "const", "if", "else", "for", "while", "switch", "case", "default", "return", "guard", "defer", "try",
        "catch", "throw", "async", "await", "public", "private", "static", "final", "init", "some", "any", "type", "interface", "export",
        "new", "this", "string", "int", "bool", "double", "float", "array", "dictionary", "optional", "result", "error", "void", "swift",
        "swiftui", "xcode", "macos", "ios", "github", "gitlab", "claude", "codex", "cursor", "beth", "slack", "linear", "jira", "docker",
        "homebrew", "readme", "makefile", "main", "test", "tests", "sources", "package",
    ]
    private static let codeCharacters = CharacterSet(charactersIn: "/\\_@=#$%&*+|~^`")
    private static let edgePunctuation = CharacterSet(charactersIn: ".,:;!?\"'()[]{}<>")

    static func matches(in text: String) -> [PIIMatch] {
        guard text.contains(where: \.isUppercase) else { return [] }
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.setLanguage(dominantLanguage(of: text), range: text.startIndex..<text.endIndex)
        var found: [PIIMatch] = []
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation, .omitOther, .joinNames]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: options) { tag, range in
            guard let tag, let kind = entityKind(for: tag), isPlausibleName(range, in: text) else { return true }
            found.append(PIIMatch(range: range, kind: kind, canonicalValue: text[range].lowercased()))
            return true
        }
        return found
    }

    private static func dominantLanguage(of text: String) -> NLLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage ?? .english
    }

    private static func entityKind(for tag: NLTag) -> PIIEntityKind? {
        switch tag {
        case .personalName: .person
        case .placeName: .location
        default: nil
        }
    }

    private static func isPlausibleName(_ range: Range<String.Index>, in text: String) -> Bool {
        let name = text[range]
        let words = name.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "-" })
        guard !words.isEmpty, !name.contains(where: \.isNumber) else { return false }
        for word in words {
            let letters = word.filter(\.isLetter)
            guard letters.count >= 2, word.first?.isUppercase == true, letters.contains(where: \.isLowercase) else { return false }
            guard !reservedWords.contains(letters.lowercased()), !hasCamelCaseJoin(String(word)) else { return false }
        }
        return !isInsideCodeRun(range, in: text)
    }

    private static func hasCamelCaseJoin(_ word: String) -> Bool {
        zip(word, word.dropFirst()).contains { $0.isLowercase && $1.isUppercase }
    }

    private static func isInsideCodeRun(_ range: Range<String.Index>, in text: String) -> Bool {
        var start = range.lowerBound
        while start > text.startIndex, !text[text.index(before: start)].isWhitespace { start = text.index(before: start) }
        var end = range.upperBound
        while end < text.endIndex, !text[end].isWhitespace { end = text.index(after: end) }
        let run = String(text[start..<end]).trimmingCharacters(in: edgePunctuation)
        if run.unicodeScalars.contains(where: codeCharacters.contains) || run.contains("::") || run.contains("->") { return true }
        return run.matches(of: /\p{L}\.\p{L}/).isEmpty == false
    }
}
