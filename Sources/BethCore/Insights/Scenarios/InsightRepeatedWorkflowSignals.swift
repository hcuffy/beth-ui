import Foundation

enum InsightRepeatedWorkflowSignals: InsightScenarioDetector {
    static let kind = InsightKind.repeatedWorkflow
    static let keyPrefix = "workflow"
    static let minimumSessions = 3
    static let stepWords = 4
    static let minimumStepTokens = 2

    private struct Pair {
        var session: String
        var first: [String]
        var second: [String]
    }

    static func candidates(input: InsightAnalysisInput) -> [InsightScenarioCandidate] {
        let pairs = collectPairs(input: input)
        let tokenSets = pairs.map { pair in
            Set(InsightScenarioWords.tokens(pair.first).map { "a:" + $0 } + InsightScenarioWords.tokens(pair.second).map { "b:" + $0 })
        }
        return InsightTokenClusterer.groups(tokenSets).compactMap { group in
            guard Set(group.map { pairs[$0].session }).count >= minimumSessions else { return nil }
            let pair = pairs[group[0]]
            let key = InsightKeys.make(keyPrefix, pair.first.joined(separator: " ") + " | " + pair.second.joined(separator: " "))
            let sample = pair.first.joined(separator: " ") + ", then " + pair.second.joined(separator: " ")
            return InsightScenarioCandidate(key: key, title: "Create a reusable workflow: \(InsightText.label(sample))", sample: sample)
        }
    }

    static func matches(key: String, input: InsightAnalysisInput) -> [InsightScenarioMatch] {
        let steps = InsightScenarioWords.steps(ofKey: key, prefix: keyPrefix)
        guard steps.count == 2 else { return [] }
        let firstTokens = InsightScenarioWords.tokens(steps[0])
        let secondTokens = InsightScenarioWords.tokens(steps[1])
        return InsightScenarioPrompts.sequences(input: input).compactMap { sequence in
            for (first, second) in zip(sequence.prompts, sequence.prompts.dropFirst()) {
                let firstWords = InsightScenarioWords.tokens(InsightText.normalizedWords(first.text, limit: stepWords))
                let secondWords = InsightScenarioWords.tokens(InsightText.normalizedWords(second.text, limit: stepWords))
                if InsightText.jaccard(firstWords, firstTokens) >= InsightTokenClusterer.similarity,
                    InsightText.jaccard(secondWords, secondTokens) >= InsightTokenClusterer.similarity
                {
                    return first.match
                }
            }
            return nil
        }
    }

    static func qualifies(_ matches: [InsightScenarioMatch]) -> Bool {
        matches.count >= minimumSessions
    }

    static func examples(for matches: [InsightScenarioMatch], candidate: InsightScenarioCandidate) -> [String] {
        ["Steps: \(InsightText.label(candidate.sample))", "In \(matches.count) separate sessions"]
    }

    private static func collectPairs(input: InsightAnalysisInput) -> [Pair] {
        var pairs: [Pair] = []
        for sequence in InsightScenarioPrompts.sequences(input: input) {
            let shaped = sequence.prompts.map { InsightText.normalizedWords($0.text, limit: stepWords) }
            for (first, second) in zip(shaped, shaped.dropFirst()) {
                let firstTokens = InsightScenarioWords.tokens(first)
                let secondTokens = InsightScenarioWords.tokens(second)
                guard firstTokens.count >= minimumStepTokens, secondTokens.count >= minimumStepTokens,
                    InsightText.jaccard(firstTokens, secondTokens) < InsightTokenClusterer.similarity
                else { continue }
                pairs.append(Pair(session: sequence.session, first: first, second: second))
            }
        }
        return pairs
    }
}
