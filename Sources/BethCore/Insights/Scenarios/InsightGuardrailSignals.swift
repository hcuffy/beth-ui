import Foundation

enum InsightGuardrailSignals: InsightScenarioDetector {
    static let kind = InsightKind.failureGuardrail
    static let keyPrefix = "guardrail"
    static let minimumFailures = 3
    static let minimumSessions = 2
    static let stallLength = 3

    static func candidates(input: InsightAnalysisInput) -> [InsightScenarioCandidate] {
        var titles: [String: String] = [:]
        for scoped in input.scopedEvents() {
            guard case .commandFailure(let failure) = scoped.event.kind else { continue }
            let label = failure.words.joined(separator: " ")
            titles[key(for: failure)] = "Add a guardrail: \(label) keeps failing at step \(failure.step)"
        }
        return titles.keys.sorted().map { InsightScenarioCandidate(key: $0, title: titles[$0] ?? $0, sample: $0) }
    }

    static func matches(key: String, input: InsightAnalysisInput) -> [InsightScenarioMatch] {
        input.scopedEvents().compactMap { scoped in
            guard case .commandFailure(let failure) = scoped.event.kind, Self.key(for: failure) == key else { return nil }
            return InsightScenarioMatch(date: scoped.event.date, session: scoped.session, tool: scoped.tool)
        }
    }

    static func qualifies(_ matches: [InsightScenarioMatch]) -> Bool {
        matches.count >= minimumFailures && Set(matches.map(\.session)).count >= minimumSessions
    }

    static func examples(for matches: [InsightScenarioMatch], candidate: InsightScenarioCandidate) -> [String] {
        let perSession = Dictionary(grouping: matches, by: \.session).mapValues(\.count)
        let stalled = perSession.values.filter { $0 >= stallLength }.count
        var lines = ["Failed in \(perSession.count) sessions"]
        if stalled > 0 { lines.append("Stalled (\(stallLength)+ failures in one session) in \(stalled) sessions") }
        return lines
    }

    static func key(for failure: InsightCommandFailure) -> String {
        InsightKeys.make(keyPrefix, "\(failure.words.joined(separator: " ")) | \(failure.step)")
    }
}
