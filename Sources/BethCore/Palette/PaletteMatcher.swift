import Foundation

public enum PaletteMatcher {
    public static let resultLimit = 50

    private enum Score: Int, Comparable {
        case other
        case subsequence
        case substring
        case wordPrefix
        case titlePrefix
        case exact

        static func < (lhs: Score, rhs: Score) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public static func ranked(_ items: [PaletteItem], query: String) -> [PaletteItem] {
        let words = normalized(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return emptyQueryOrder(items) }
        let whole = words.joined(separator: " ")
        let scored: [(item: PaletteItem, score: Score)] = items.compactMap { item in
            let title = normalized(item.title)
            guard words.allSatisfy({ matches($0, item: item, title: title) }) else { return nil }
            return (item, score(whole: whole, words: words, title: title))
        }
        let sorted = scored.sorted { left, right in
            if left.score != right.score { return left.score > right.score }
            if left.item.group != right.item.group { return left.item.group < right.item.group }
            return left.item.title.localizedStandardCompare(right.item.title) == .orderedAscending
        }
        return Array(sorted.prefix(resultLimit).map(\.item))
    }

    static func bestMatch(_ items: [PaletteItem], query: String) -> PaletteItem? {
        let words = normalized(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return nil }
        let whole = words.joined(separator: " ")
        let scored: [(item: PaletteItem, score: Score)] = items.filter { $0.group != .ask }.compactMap { item in
            let title = normalized(item.title)
            guard words.allSatisfy({ matches($0, item: item, title: title) }) else { return nil }
            return (item, score(whole: whole, words: words, title: title))
        }
        guard let top = scored.map(\.score).max(), top >= .wordPrefix else { return nil }
        let leaders = scored.filter { $0.score == top }
        return leaders.count == 1 ? leaders.first?.item : nil
    }

    public static func results(_ items: [PaletteItem], query: String) -> [PaletteItem] {
        let withoutAsk = items.filter { $0.group != .ask }
        let ranked = ranked(withoutAsk, query: query)
        guard let ask = PaletteAsk.item(for: query) else { return ranked }
        return ranked + [ask]
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func emptyQueryOrder(_ items: [PaletteItem]) -> [PaletteItem] {
        let leading = items.filter { $0.group == .navigation || $0.group == .action }
        let rest = items.filter { $0.group != .navigation && $0.group != .action }
            .sorted { left, right in
                if left.group != right.group { return left.group < right.group }
                return left.title.localizedStandardCompare(right.title) == .orderedAscending
            }
        return Array((leading + rest).prefix(resultLimit))
    }

    private static func score(whole: String, words: [String], title: String) -> Score {
        if title == whole { return .exact }
        if title.hasPrefix(whole) { return .titlePrefix }
        let titleWords = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        if words.allSatisfy({ word in titleWords.contains { $0.hasPrefix(word) } }) { return .wordPrefix }
        if title.contains(whole) { return .substring }
        if isSubsequence(whole.filter { !$0.isWhitespace }, of: title) { return .subsequence }
        return .other
    }

    private static func matches(_ word: String, item: PaletteItem, title: String) -> Bool {
        if title.contains(word) { return true }
        if let subtitle = item.subtitle, normalized(subtitle).contains(word) { return true }
        if item.keywords.contains(where: { normalized($0).contains(word) }) { return true }
        return word.count >= 3 && isSubsequence(word, of: title)
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        guard !needle.isEmpty else { return false }
        var remaining = needle[...]
        for character in haystack where character == remaining.first {
            remaining = remaining.dropFirst()
            if remaining.isEmpty { return true }
        }
        return false
    }
}
