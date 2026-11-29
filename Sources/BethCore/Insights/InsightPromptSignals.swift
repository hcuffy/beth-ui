import Foundation

enum InsightPromptSignals {
    static let minimumClusterSize = 5
    static let minimumWords = 3
    static let similarity = 0.6
    static let keyPrefix = "prompt"

    private struct Entry {
        var date: Date
        var text: String
        var tokens: Set<String>
        var words: [String]
    }

    private struct Cluster {
        var representative: Set<String>
        var words: [String]
        var members: [Entry]
    }

    static func detect(input: InsightAnalysisInput) -> InsightSignalOutput {
        let entries = input.keyedEvents().compactMap { pair -> Entry? in
            guard case .prompt(let text) = pair.event.kind else { return nil }
            let words = InsightText.normalizedWords(text)
            guard words.count >= minimumWords else { return nil }
            return Entry(date: pair.event.date, text: text, tokens: Set(words), words: words)
        }.sorted { $0.date < $1.date }
        let recentStart = input.cutoff(days: 7)
        var clusters: [Cluster] = []
        for entry in entries where entry.date >= recentStart {
            if let index = clusters.firstIndex(where: { InsightText.jaccard($0.representative, entry.tokens) >= similarity }) {
                clusters[index].members.append(entry)
            } else {
                clusters.append(Cluster(representative: entry.tokens, words: entry.words, members: [entry]))
            }
        }
        var output = InsightSignalOutput()
        var keyed: [String: Set<String>] = [:]
        for cluster in clusters where cluster.members.count >= minimumClusterSize {
            let key = InsightKeys.make(keyPrefix, cluster.words.joined(separator: " "))
            keyed[key] = cluster.representative
            output.insights.append(input.insight(from: draft(for: cluster, key: key)))
        }
        for tracked in input.trackedKeys where tracked.hasPrefix(keyPrefix + ": ") {
            let words = tracked.dropFirst(keyPrefix.count + 2).split(separator: " ").map(String.init)
            keyed[tracked] = Set(words)
        }
        for (key, tokens) in keyed {
            output.occurrences[key] = entries.filter { InsightText.jaccard(tokens, $0.tokens) >= similarity }.map(\.date)
        }
        return output
    }

    private static func draft(for cluster: Cluster, key: String) -> InsightDraft {
        var seen: Set<String> = []
        let examples = cluster.members.map { InsightText.label($0.text) }.filter { seen.insert($0).inserted }
        return InsightDraft(
            kind: .createSkill, key: key, title: "Create a skill: \(InsightText.label(cluster.members[0].text))", count: cluster.members.count,
            windowDays: 7, examples: examples)
    }
}
