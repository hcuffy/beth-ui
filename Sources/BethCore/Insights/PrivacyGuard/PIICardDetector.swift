import Foundation

enum PIICardDetector {
    private static let maximumGroups = 6

    static func matches(in text: String) -> [PIIMatch] {
        var found: [PIIMatch] = []
        for run in text.matches(of: /\d+(?:[ -]\d+)*/) {
            let groups = text[run.range].matches(of: /\d+/).map(\.range)
            found.append(contentsOf: cardMatches(groups: groups, in: text))
        }
        return found
    }

    static func isPlausibleCardNumber(_ digits: String) -> Bool {
        guard (13...19).contains(digits.count), PIIChecksums.isValidLuhn(digits) else { return false }
        let prefix = { (length: Int) in Int(digits.prefix(length)) ?? 0 }
        let count = digits.count
        switch digits.first {
        case "4": return [13, 16, 19].contains(count)
        case "5": return count == 16 && (51...55).contains(prefix(2))
        case "2": return count == 16 && (2221...2720).contains(prefix(4))
        case "3":
            if [34, 37].contains(prefix(2)) { return count == 15 }
            if (3528...3589).contains(prefix(4)) { return (16...19).contains(count) }
            return ([36, 38, 39].contains(prefix(2)) || (300...305).contains(prefix(3))) && (14...19).contains(count)
        case "6":
            if prefix(2) == 62 || prefix(4) == 6011 || prefix(2) == 65 || (644...649).contains(prefix(3)) { return (16...19).contains(count) }
            return false
        default: return false
        }
    }

    private static func cardMatches(groups: [Range<String.Index>], in text: String) -> [PIIMatch] {
        var found: [PIIMatch] = []
        var start = 0
        while start < groups.count {
            var matched: PIIMatch?
            let lastEnd = min(groups.count - 1, start + maximumGroups - 1)
            for end in stride(from: lastEnd, through: start, by: -1) {
                let range = groups[start].lowerBound..<groups[end].upperBound
                let digits = text[range].filter(\.isNumber)
                guard isPlausibleCardNumber(digits), PIIBoundary.isIsolatedNumber(range, in: text) else { continue }
                matched = PIIMatch(range: range, kind: .creditCard, canonicalValue: digits)
                start = end
                break
            }
            if let matched { found.append(matched) }
            start += 1
        }
        return found
    }
}
