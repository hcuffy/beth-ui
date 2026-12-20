import Foundation

enum PIIIBANDetector {
    static func matches(in text: String) -> [PIIMatch] {
        text.matches(of: /[A-Za-z]{2}\d{2}/).compactMap { start in
            guard let expectedLength = PIIChecksums.ibanLengths[String(text[start.range].prefix(2)).uppercased()] else { return nil }
            guard !PIIBoundary.isWordCharacter(PIIBoundary.character(before: start.range.lowerBound, in: text)) else { return nil }
            guard let end = endIndex(consuming: expectedLength, from: start.range.lowerBound, in: text) else { return nil }
            let range = start.range.lowerBound..<end
            let candidate = String(text[range])
            guard PIIChecksums.isValidIBAN(candidate), PIIBoundary.isIsolatedWord(range, in: text) else { return nil }
            return PIIMatch(range: range, kind: .iban, canonicalValue: candidate.filter { !$0.isWhitespace }.uppercased())
        }
    }

    private static func endIndex(consuming count: Int, from start: String.Index, in text: String) -> String.Index? {
        var index = start
        var consumed = 0
        while index < text.endIndex, consumed < count {
            let character = text[index]
            if character.isASCII, character.isLetter || character.isNumber {
                consumed += 1
            } else if character != " " || consumed == 0 {
                return nil
            }
            index = text.index(after: index)
        }
        return consumed == count ? index : nil
    }
}
