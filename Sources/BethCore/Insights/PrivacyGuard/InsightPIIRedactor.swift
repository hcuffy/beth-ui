import Foundation

public struct InsightPIIRedactor: Sendable {
    private let configuration: PrivacyGuardConfiguration

    public init(configuration: PrivacyGuardConfiguration) {
        self.configuration = configuration
    }

    public func redact(_ text: String, session: InsightRedactionSession) -> String {
        session.reserveNumbers(in: text)
        let accepted = resolvedMatches(in: text)
        guard !accepted.isEmpty else { return text }
        var result = ""
        var cursor = text.startIndex
        for match in accepted {
            result += text[cursor..<match.range.lowerBound]
            result += session.placeholder(for: match.kind, value: match.canonicalValue)
            cursor = match.range.upperBound
        }
        result += text[cursor...]
        return result
    }

    private func resolvedMatches(in text: String) -> [PIIMatch] {
        let allowed = Set(configuration.allowTerms.map(Self.normalized).filter { !$0.isEmpty })
        let candidates = candidateMatches(in: text).filter { match in
            match.kind == .denyTerm || !allowed.contains(Self.normalized(String(text[match.range])))
        }
        let ranked = candidates.sorted { left, right in
            if left.kind.priority != right.kind.priority { return left.kind.priority < right.kind.priority }
            let leftLength = text.distance(from: left.range.lowerBound, to: left.range.upperBound)
            let rightLength = text.distance(from: right.range.lowerBound, to: right.range.upperBound)
            if leftLength != rightLength { return leftLength > rightLength }
            return left.range.lowerBound < right.range.lowerBound
        }
        var accepted: [PIIMatch] = []
        for match in ranked where !accepted.contains(where: { $0.range.overlaps(match.range) }) {
            accepted.append(match)
        }
        return accepted.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private func candidateMatches(in text: String) -> [PIIMatch] {
        var candidates = denyMatches(in: text)
        if configuration.redactsPersonalData { candidates += personalDataMatches(in: text) }
        if configuration.redactsNames { candidates += PIINameDetector.matches(in: text) }
        return candidates
    }

    private func personalDataMatches(in text: String) -> [PIIMatch] {
        var found = text.contains("@") ? PIIContactDetector.emailMatches(in: text) : []
        guard text.contains(where: \.isNumber) else { return found }
        found += PIIContactDetector.numberMatches(in: text) + PIICardDetector.matches(in: text)
        found += PIIIBANDetector.matches(in: text) + PIIAddressDetector.matches(in: text)
        return found
    }

    private func denyMatches(in text: String) -> [PIIMatch] {
        var found: [PIIMatch] = []
        for term in Set(configuration.denyTerms.map(Self.normalized).filter { !$0.isEmpty }) {
            var searchStart = text.startIndex
            while searchStart < text.endIndex, let range = text.range(of: term, options: .caseInsensitive, range: searchStart..<text.endIndex) {
                searchStart = range.upperBound
                guard PIIBoundary.isIsolatedWord(range, in: text) else { continue }
                found.append(PIIMatch(range: range, kind: .denyTerm, canonicalValue: term))
            }
        }
        return found
    }

    private static func normalized(_ term: String) -> String {
        term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
