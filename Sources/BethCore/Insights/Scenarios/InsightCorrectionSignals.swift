import Foundation

enum InsightCorrectionSignals: InsightScenarioDetector {
    static let kind = InsightKind.recurringCorrection
    static let keyPrefix = "correction"
    static let minimumCorrections = 3
    static let minimumSessions = 2

    static func candidates(input: InsightAnalysisInput) -> [InsightScenarioCandidate] {
        let rules = InsightScenarioPrompts.entries(input: input).compactMap { entry -> (entry: InsightScenarioEntry, words: [String])? in
            InsightCorrectionExtractor.ruleWords(from: entry.text).map { (entry, $0) }
        }
        let groups = InsightTokenClusterer.groups(rules.map { InsightScenarioWords.tokens($0.words) })
        return groups.compactMap { group in
            guard group.count >= minimumCorrections else { return nil }
            let phrase = rules[group[0]].words.joined(separator: " ")
            return InsightScenarioCandidate(
                key: InsightKeys.make(keyPrefix, phrase), title: "Encode a rule: \(InsightText.label(phrase))", sample: phrase)
        }
    }

    static func matches(key: String, input: InsightAnalysisInput) -> [InsightScenarioMatch] {
        let tokens = InsightScenarioWords.tokens(InsightScenarioWords.wordsOfKey(key, prefix: keyPrefix))
        return InsightScenarioPrompts.entries(input: input).compactMap { entry in
            guard let words = InsightCorrectionExtractor.ruleWords(from: entry.text),
                InsightText.jaccard(InsightScenarioWords.tokens(words), tokens) >= InsightTokenClusterer.similarity
            else { return nil }
            return entry.match
        }
    }

    static func qualifies(_ matches: [InsightScenarioMatch]) -> Bool {
        matches.count >= minimumCorrections && Set(matches.map(\.session)).count >= minimumSessions
    }

    static func examples(for matches: [InsightScenarioMatch], candidate: InsightScenarioCandidate) -> [String] {
        [InsightText.label(candidate.sample), "In \(Set(matches.map(\.session)).count) separate sessions"]
    }
}
