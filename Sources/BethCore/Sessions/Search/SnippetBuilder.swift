import Foundation

public enum SnippetBuilder {
    static let charactersBefore = 50
    static let charactersAfter = 110

    public static func snippet(in text: String, words: [String]) -> SearchSnippet {
        let first = SearchText.highlightRanges(of: words, in: text).first
        let anchor = first?.lowerBound ?? text.startIndex
        let start = text.index(anchor, offsetBy: -charactersBefore, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(anchor, offsetBy: charactersAfter, limitedBy: text.endIndex) ?? text.endIndex
        let window = text[start..<end].split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        let shown = (start > text.startIndex ? "…" : "") + window + (end < text.endIndex ? "…" : "")
        return SearchSnippet(text: shown, highlights: SearchText.highlightRanges(of: words, in: shown))
    }
}
