import Foundation

enum PIIMatchResolver {
    static func resolve(_ candidates: [PIIMatch], in text: String) -> [PIIMatch] {
        let denyMatches = unionOfOverlappingDenies(candidates.filter { $0.kind == .denyTerm }, in: text)
        var accepted = disjoint(candidates.filter { $0.kind != .denyTerm }, in: text)
        var acceptedDenies: [PIIMatch] = []
        for deny in longestFirst(denyMatches, in: text) where !acceptedDenies.contains(where: { $0.range.overlaps(deny.range) }) {
            let overlapped = accepted.filter { $0.range.overlaps(deny.range) }
            guard !overlapped.isEmpty else {
                acceptedDenies.append(deny)
                continue
            }
            accepted.removeAll { match in overlapped.contains { $0.range == match.range } }
            accepted.append(merged(deny, with: overlapped, in: text))
        }
        let combined = disjoint(accepted + acceptedDenies, in: text)
        return combined.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func unionOfOverlappingDenies(_ denies: [PIIMatch], in text: String) -> [PIIMatch] {
        var unions: [PIIMatch] = []
        for deny in denies.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            guard let last = unions.last, last.range.overlaps(deny.range) else {
                unions.append(deny)
                continue
            }
            let range = last.range.lowerBound..<max(last.range.upperBound, deny.range.upperBound)
            unions[unions.count - 1] = PIIMatch(range: range, kind: .denyTerm, canonicalValue: text[range].lowercased())
        }
        return unions
    }

    private static func merged(_ deny: PIIMatch, with overlapped: [PIIMatch], in text: String) -> PIIMatch {
        let lower = ([deny.range.lowerBound] + overlapped.map(\.range.lowerBound)).min() ?? deny.range.lowerBound
        let upper = ([deny.range.upperBound] + overlapped.map(\.range.upperBound)).max() ?? deny.range.upperBound
        let range = lower..<upper
        let longest = longestFirst(overlapped, in: text).first ?? deny
        let canonicalValue = range == longest.range ? longest.canonicalValue : text[range].lowercased()
        return PIIMatch(range: range, kind: longest.kind, canonicalValue: canonicalValue)
    }

    private static func disjoint(_ matches: [PIIMatch], in text: String) -> [PIIMatch] {
        let ranked = matches.sorted { left, right in
            if left.kind.priority != right.kind.priority { return left.kind.priority < right.kind.priority }
            return isLonger(left, than: right, in: text)
        }
        var accepted: [PIIMatch] = []
        for match in ranked where !accepted.contains(where: { $0.range.overlaps(match.range) }) {
            accepted.append(match)
        }
        return accepted
    }

    private static func longestFirst(_ matches: [PIIMatch], in text: String) -> [PIIMatch] {
        matches.sorted { isLonger($0, than: $1, in: text) }
    }

    private static func isLonger(_ left: PIIMatch, than right: PIIMatch, in text: String) -> Bool {
        let leftLength = text.distance(from: left.range.lowerBound, to: left.range.upperBound)
        let rightLength = text.distance(from: right.range.lowerBound, to: right.range.upperBound)
        if leftLength != rightLength { return leftLength > rightLength }
        return left.range.lowerBound < right.range.lowerBound
    }
}
