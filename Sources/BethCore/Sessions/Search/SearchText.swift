import Foundation

public enum SearchText {
    static let comparisonOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    static let maximumHighlights = 50

    public static func fold(_ text: String) -> String {
        text.folding(options: comparisonOptions, locale: nil)
    }

    public static func words(in query: String) -> [String] {
        fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    static func contains(_ folded: String, word: String) -> Bool {
        var haystack = folded
        var needle = word
        return haystack.withUTF8 { haystackBytes in
            needle.withUTF8 { needleBytes in
                guard let haystackBase = haystackBytes.baseAddress, let needleBase = needleBytes.baseAddress,
                    haystackBytes.count >= needleBytes.count
                else { return needleBytes.isEmpty }
                return memmem(haystackBase, haystackBytes.count, needleBase, needleBytes.count) != nil
            }
        }
    }

    public static func highlightRanges(of words: [String], in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        for word in words where !word.isEmpty {
            var cursor = text.startIndex
            while cursor < text.endIndex, ranges.count < maximumHighlights,
                let found = text.range(of: word, options: comparisonOptions, range: cursor..<text.endIndex)
            {
                ranges.append(found)
                cursor = found.upperBound
            }
        }
        return merged(ranges.sorted { $0.lowerBound < $1.lowerBound })
    }

    private static func merged(_ sorted: [Range<String.Index>]) -> [Range<String.Index>] {
        var result: [Range<String.Index>] = []
        for range in sorted {
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                result.append(range)
            }
        }
        return result
    }
}
