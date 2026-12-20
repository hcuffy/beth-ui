import Foundation

struct InsightScenarioCandidate: Sendable {
    var key: String
    var title: String
    var sample: String
}

struct InsightScenarioMatch: Equatable, Sendable {
    var date: Date
    var session: String
    var tool: InsightSessionTool
}

protocol InsightScenarioDetector {
    static var kind: InsightKind { get }
    static var keyPrefix: String { get }
    static func candidates(input: InsightAnalysisInput) -> [InsightScenarioCandidate]
    static func matches(key: String, input: InsightAnalysisInput) -> [InsightScenarioMatch]
    static func qualifies(_ matches: [InsightScenarioMatch]) -> Bool
    static func examples(for matches: [InsightScenarioMatch], candidate: InsightScenarioCandidate) -> [String]
}

struct InsightScenarioEntry: Equatable, Sendable {
    var session: String
    var tool: InsightSessionTool
    var date: Date
    var text: String

    var match: InsightScenarioMatch { InsightScenarioMatch(date: date, session: session, tool: tool) }
}

struct InsightPromptSequence: Sendable {
    var session: String
    var tool: InsightSessionTool
    var prompts: [InsightScenarioEntry]
}

enum InsightScenarioPrompts {
    static let maximumEntries = 4000

    static func sequences(input: InsightAnalysisInput) -> [InsightPromptSequence] {
        let start = input.cutoff(days: 30)
        let all = (input.sessions ?? []).compactMap { session -> InsightPromptSequence? in
            let prompts = session.events.compactMap { event -> InsightScenarioEntry? in
                guard event.date >= start, case .prompt(let text) = event.kind else { return nil }
                return InsightScenarioEntry(session: session.id, tool: session.tool, date: event.date, text: text)
            }
            return prompts.isEmpty ? nil : InsightPromptSequence(session: session.id, tool: session.tool, prompts: prompts)
        }
        return bounded(all)
    }

    static func entries(input: InsightAnalysisInput) -> [InsightScenarioEntry] {
        sequences(input: input).flatMap(\.prompts).sorted(by: isOrdered)
    }

    private static func bounded(_ sequences: [InsightPromptSequence]) -> [InsightPromptSequence] {
        guard sequences.reduce(0, { $0 + $1.prompts.count }) > maximumEntries else { return sequences }
        let located = sequences.enumerated().flatMap { sequenceIndex, sequence in
            sequence.prompts.enumerated().map { (sequenceIndex: sequenceIndex, promptIndex: $0.offset, entry: $0.element) }
        }
        let newest = located.sorted { isOrdered($0.entry, $1.entry) }.suffix(maximumEntries)
        let kept = Dictionary(grouping: newest, by: \.sequenceIndex).mapValues { Set($0.map(\.promptIndex)) }
        return sequences.enumerated().compactMap { index, sequence in
            guard let promptIndexes = kept[index] else { return nil }
            let prompts = sequence.prompts.enumerated().filter { promptIndexes.contains($0.offset) }.map(\.element)
            return InsightPromptSequence(session: sequence.session, tool: sequence.tool, prompts: prompts)
        }
    }

    static func isOrdered(_ left: InsightScenarioEntry, _ right: InsightScenarioEntry) -> Bool {
        if left.date != right.date { return left.date < right.date }
        return left.session != right.session ? left.session < right.session : left.text < right.text
    }
}

enum InsightScenarioWords {
    static func tokens(_ words: [String]) -> Set<String> {
        Set(words).subtracting(InsightText.stopwords).filter { $0.count > 1 }
    }

    static func wordsOfKey(_ key: String, prefix: String) -> [String] {
        key.dropFirst(prefix.count + 2).split(separator: " ").map(String.init)
    }

    static func steps(ofKey key: String, prefix: String) -> [[String]] {
        key.dropFirst(prefix.count + 2).components(separatedBy: " | ").map { $0.split(separator: " ").map(String.init) }
    }

    static func overlap(_ left: Set<String>, _ right: Set<String>) -> Double {
        let smaller = min(left.count, right.count)
        guard smaller > 0 else { return 0 }
        return Double(left.intersection(right).count) / Double(smaller)
    }
}

enum InsightTokenClusterer {
    static let similarity = 0.6

    static func groups(_ tokenSets: [Set<String>]) -> [[Int]] {
        var representatives: [Set<String>] = []
        var members: [[Int]] = []
        var index: [String: [Int]] = [:]
        for (position, tokens) in tokenSets.enumerated() where !tokens.isEmpty {
            let nearby = Set(tokens.flatMap { index[$0] ?? [] }).sorted()
            if let found = nearby.first(where: { InsightText.jaccard(representatives[$0], tokens) >= similarity }) {
                members[found].append(position)
            } else {
                representatives.append(tokens)
                members.append([position])
                for token in tokens { index[token, default: []].append(representatives.count - 1) }
            }
        }
        return members
    }
}
