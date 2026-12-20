import Foundation

enum PIIBoundary {
    static func isIsolatedWord(_ range: Range<String.Index>, in text: String) -> Bool {
        let before = character(before: range.lowerBound, in: text)
        let after = character(at: range.upperBound, in: text)
        return !isWordCharacter(before) && !isWordCharacter(after)
    }

    static func isIsolatedNumber(_ range: Range<String.Index>, in text: String) -> Bool {
        guard isIsolatedWord(range, in: text) else { return false }
        if let before = character(before: range.lowerBound, in: text), isNumberJoiner(before),
            let beforeJoiner = character(before: text.index(before: range.lowerBound), in: text), beforeJoiner.isNumber
        {
            return false
        }
        if let after = character(at: range.upperBound, in: text), isNumberJoiner(after),
            let afterJoiner = character(at: text.index(after: range.upperBound), in: text), afterJoiner.isNumber
        {
            return false
        }
        return true
    }

    static func character(before index: String.Index, in text: String) -> Character? {
        guard index > text.startIndex else { return nil }
        return text[text.index(before: index)]
    }

    static func character(at index: String.Index, in text: String) -> Character? {
        guard index < text.endIndex else { return nil }
        return text[index]
    }

    static func isWordCharacter(_ character: Character?) -> Bool {
        guard let character else { return false }
        return character.isLetter || character.isNumber || character == "_"
    }

    private static func isNumberJoiner(_ character: Character) -> Bool {
        character == "-" || character == "." || character == ","
    }
}
