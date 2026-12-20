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
    private static let nameParticles: Set<String> = [
        "van", "von", "der", "den", "de", "del", "della", "di", "da", "du", "la", "le", "al", "el", "bin", "ibn", "ter", "ten", "dos", "das",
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
            let fullRange = kind == .person ? includingLeadingParticles(range, in: text) : range
            found.append(PIIMatch(range: fullRange, kind: kind, canonicalValue: text[fullRange].lowercased()))
            return true
        }
        return mergingAcrossInitials(found, in: text)
    }

    private static func mergingAcrossInitials(_ matches: [PIIMatch], in text: String) -> [PIIMatch] {
        var merged: [PIIMatch] = []
        for match in matches {
            guard let previous = merged.last, previous.kind == .person || match.kind == .person,
                text[previous.range.upperBound..<match.range.lowerBound].wholeMatch(of: /\s+(?:[A-Z]\.\s+)+/) != nil
            else {
                merged.append(match)
                continue
            }
            let range = previous.range.lowerBound..<match.range.upperBound
            merged[merged.count - 1] = PIIMatch(range: range, kind: .person, canonicalValue: text[range].lowercased())
        }
        return merged
    }

    private static func dominantLanguage(of text: String) -> NLLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let detected = recognizer.dominantLanguage, NLTagger.availableTagSchemes(for: .word, language: detected).contains(.nameType) else {
            return .english
        }
        return detected
    }

    private static func includingLeadingParticles(_ range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var lower = range.lowerBound
        while let particleStart = precedingParticleStart(before: lower, in: text) { lower = particleStart }
        return lower..<range.upperBound
    }

    private static func precedingParticleStart(before index: String.Index, in text: String) -> String.Index? {
        var wordEnd = index
        while wordEnd > text.startIndex, text[text.index(before: wordEnd)] == " " { wordEnd = text.index(before: wordEnd) }
        guard wordEnd < index else { return nil }
        var wordStart = wordEnd
        while wordStart > text.startIndex, text[text.index(before: wordStart)].isLetter { wordStart = text.index(before: wordStart) }
        let word = text[wordStart..<wordEnd]
        guard nameParticles.contains(String(word)), word.allSatisfy(\.isLowercase) else { return nil }
        return wordStart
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
        for (index, word) in words.enumerated() {
            let isInner = index > 0 && index < words.count - 1
            guard isPlausibleWord(word, isInner: isInner) else { return false }
        }
        return !isInsideCodeRun(range, in: text)
    }

    private static func isPlausibleWord(_ word: Substring, isInner: Bool) -> Bool {
        let letters = word.filter(\.isLetter)
        if isInner, nameParticles.contains(letters.lowercased()), word.first?.isLowercase == true { return true }
        if isInner, letters.count == 1, word.first?.isUppercase == true { return true }
        guard letters.count >= 2, word.first?.isUppercase == true, letters.contains(where: \.isLowercase) else { return false }
        return !reservedWords.contains(letters.lowercased()) && !hasCodeCamelCase(String(word))
    }

    private static func hasCodeCamelCase(_ word: String) -> Bool {
        guard zip(word, word.dropFirst()).contains(where: { $0.isLowercase && $1.isUppercase }) else { return false }
        return word.wholeMatch(of: /(?:Mc|Mac|De|Di|Da|Du|Le|La|Van|Von|Fitz)[A-Z][a-z]+/) == nil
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
