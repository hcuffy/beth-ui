import Foundation

enum InsightGitFixupGroup: String, CaseIterable, Sendable {
    case format
    case lint
    case typo
    case fixup

    var title: String {
        switch self {
        case .format: "Run `make format` before committing"
        case .lint: "Run `make lint` before committing"
        case .typo: "Check spelling before committing"
        case .fixup: "Squash fixup commits before pushing"
        }
    }

    static func group(for subject: String) -> InsightGitFixupGroup? {
        let lowered = subject.lowercased()
        if lowered.hasPrefix("fixup!") || lowered.hasPrefix("squash!") { return .fixup }
        let words = Set(InsightGitSignals.words(of: lowered))
        if !words.isDisjoint(with: ["lint", "lints", "linting", "linter"]) { return .lint }
        if !words.isDisjoint(with: ["format", "formatting", "formatted"]) { return .format }
        if !words.isDisjoint(with: ["typo", "typos"]) { return .typo }
        return nil
    }
}

enum InsightGitSignals {
    static let minimumFixups = 3
    static let minimumReverts = 2
    static let minimumFileFixes = 3
    private static let fixWords: Set<String> = ["fix", "fixes", "fixed", "fixing"]

    static func words(of text: String) -> [String] {
        String(text.map { $0.isLetter ? $0 : " " }).split(separator: " ").map(String.init)
    }

    static func detect(repositories: [InsightGitRepositoryLog], input: InsightAnalysisInput) -> InsightSignalOutput {
        let monthStart = input.cutoff(days: 30)
        let weekStart = input.cutoff(days: 7)
        var output = InsightSignalOutput()
        let recent = repositories.map { InsightGitRepositoryLog(name: $0.name, commits: $0.commits.filter { $0.date >= monthStart }) }
        let commits = recent.flatMap(\.commits).sorted { $0.date > $1.date }
        for group in InsightGitFixupGroup.allCases {
            let key = InsightKeys.make("git-fixup", group.rawValue)
            let matching = commits.filter { InsightGitFixupGroup.group(for: $0.subject) == group }
            output.occurrences[key] = matching.map(\.date)
            let week = matching.filter { $0.date >= weekStart }
            guard week.count >= minimumFixups else { continue }
            let draft = InsightDraft(
                kind: .automateStep, key: key, title: group.title, count: week.count, windowDays: 7, examples: examples(of: week))
            output.insights.append(input.insight(from: draft))
        }
        let revertKey = InsightKeys.make("revert", "commits")
        let reverts = commits.filter { $0.subject.lowercased().hasPrefix("revert") }
        output.occurrences[revertKey] = reverts.map(\.date)
        if reverts.count >= minimumReverts {
            let draft = InsightDraft(
                kind: .fixRecurringFailure, key: revertKey, title: "Find out why commits keep being reverted", count: reverts.count,
                windowDays: 30, examples: examples(of: reverts))
            output.insights.append(input.insight(from: draft))
        }
        output.append(fileFixes(recent, input: input))
        return output
    }

    private static func fileFixes(_ repositories: [InsightGitRepositoryLog], input: InsightAnalysisInput) -> InsightSignalOutput {
        var output = InsightSignalOutput()
        for repository in repositories {
            var fixes: [String: [InsightGitCommit]] = [:]
            for commit in repository.commits where words(of: commit.subject.lowercased()).first.map(fixWords.contains) ?? false {
                for file in Set(commit.files) { fixes[file, default: []].append(commit) }
            }
            for (file, fixCommits) in fixes {
                let key = InsightKeys.make("fix-file", "\(repository.name)/\(file)")
                let isTracked = input.trackedKeys.contains(key)
                guard fixCommits.count >= minimumFileFixes || isTracked else { continue }
                output.occurrences[key] = fixCommits.map(\.date)
                guard fixCommits.count >= minimumFileFixes else { continue }
                let draft = InsightDraft(
                    kind: .fixRecurringFailure, key: key, title: "Fix commits keep touching \(file)", count: fixCommits.count, windowDays: 30,
                    examples: examples(of: fixCommits.sorted { $0.date > $1.date }))
                output.insights.append(input.insight(from: draft))
            }
        }
        return output
    }

    private static func examples(of commits: [InsightGitCommit]) -> [String] {
        var seen: Set<String> = []
        return commits.map(\.subject).filter { seen.insert($0).inserted }.prefix(3).map { $0 }
    }
}
