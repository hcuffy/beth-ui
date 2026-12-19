import Foundation

enum InsightPeriodicCheckSignals: InsightScenarioDetector {
    static let kind = InsightKind.periodicCheck
    static let keyPrefix = "routine"
    static let minimumOccurrences = 3
    static let minimumDays = 3
    static let minimumSpan: TimeInterval = 7 * 24 * 3600
    static let wordLimit = 6
    static let checkWords: Set<String> = [
        "review", "audit", "check", "status", "summarize", "summary", "report", "triage", "inspect", "verify", "scan", "standup", "health",
    ]

    static func candidates(input: InsightAnalysisInput) -> [InsightScenarioCandidate] {
        let entries = InsightScenarioPrompts.entries(input: input)
        let shaped = entries.map { InsightText.normalizedWords($0.text, limit: wordLimit) }
        let groups = InsightTokenClusterer.groups(shaped.map(InsightScenarioWords.tokens))
        return groups.compactMap { group in
            guard group.count >= minimumOccurrences,
                group.contains(where: { !InsightScenarioWords.tokens(shaped[$0]).isDisjoint(with: checkWords) })
            else { return nil }
            let phrase = shaped[group[0]].joined(separator: " ")
            return InsightScenarioCandidate(
                key: InsightKeys.make(keyPrefix, phrase), title: "Make it a routine: \(InsightText.label(phrase))", sample: phrase)
        }
    }

    static func matches(key: String, input: InsightAnalysisInput) -> [InsightScenarioMatch] {
        let tokens = InsightScenarioWords.tokens(InsightScenarioWords.wordsOfKey(key, prefix: keyPrefix))
        return InsightScenarioPrompts.entries(input: input).compactMap { entry in
            let entryTokens = InsightScenarioWords.tokens(InsightText.normalizedWords(entry.text, limit: wordLimit))
            return InsightText.jaccard(entryTokens, tokens) >= InsightTokenClusterer.similarity ? entry.match : nil
        }
    }

    static func qualifies(_ matches: [InsightScenarioMatch]) -> Bool {
        let dates = matches.map(\.date).sorted()
        guard matches.count >= minimumOccurrences, let first = dates.first, let last = dates.last else { return false }
        return dayCount(dates) >= minimumDays && last.timeIntervalSince(first) >= minimumSpan
    }

    static func examples(for matches: [InsightScenarioMatch], candidate: InsightScenarioCandidate) -> [String] {
        let dates = matches.map(\.date).sorted()
        let weeks = Set(dates.map { Int($0.timeIntervalSince(dates[0]) / minimumSpan) }).count
        return [InsightText.label(candidate.sample), "On \(dayCount(dates)) different days in \(weeks) different weeks"]
    }

    private static func dayCount(_ dates: [Date]) -> Int {
        Set(dates.map { Int(floor($0.timeIntervalSince1970 / InsightAnalysisInput.day)) }).count
    }
}
