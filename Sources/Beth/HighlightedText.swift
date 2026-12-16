import SwiftUI

enum HighlightedText {
    static func attributed(_ text: String, ranges: [Range<String.Index>]) -> AttributedString {
        var attributed = AttributedString(text)
        for range in ranges {
            guard let converted = Range(range, in: attributed) else { continue }
            attributed[converted].backgroundColor = .yellow.opacity(0.4)
            attributed[converted].inlinePresentationIntent = .stronglyEmphasized
        }
        return attributed
    }
}
