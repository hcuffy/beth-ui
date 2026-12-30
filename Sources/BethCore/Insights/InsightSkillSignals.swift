import Foundation

enum InsightSkillSignals {
    static let minimumCorrections = 3
    static let correctionTurns = 3
    static let nameSimilarity = 0.5
    static let descriptionSimilarity = 0.6

    private struct Invocation {
        var name: String
        var date: Date
        var isCorrected: Bool
    }

    static func detect(input: InsightAnalysisInput) -> InsightSignalOutput {
        let skills = uniqueSkills(input.skills ?? [])
        let installed = Set(skills.map { $0.name.lowercased() })
        let invocations = collectInvocations(input: input, installed: installed)
        var output = InsightSignalOutput()
        for (name, items) in Dictionary(grouping: invocations, by: \.name) {
            output.occurrences[InsightKeys.make("used", name)] = items.map(\.date)
            let corrected = items.filter(\.isCorrected)
            let key = InsightKeys.make("corrected", name)
            output.occurrences[key] = corrected.map(\.date)
            guard corrected.count >= minimumCorrections else { continue }
            let draft = InsightDraft(
                kind: .adjustSkill, key: key, title: "Adjust skill \(name): corrected \(corrected.count) times", count: corrected.count,
                windowDays: 30, examples: ["Skill \(name)"])
            output.insights.append(input.insight(from: draft))
        }
        let usedDates = Dictionary(grouping: invocations, by: \.name).mapValues { $0.map(\.date) }
        for skill in skills { output.occurrences[InsightKeys.make("unused", skill.name.lowercased())] = usedDates[skill.name.lowercased()] ?? [] }
        for tracked in input.trackedKeys where tracked.hasPrefix("unused: ") {
            output.occurrences[tracked] = usedDates[String(tracked.dropFirst("unused: ".count))] ?? []
        }
        if let sessions = input.sessions, !sessions.isEmpty, input.skills != nil {
            let used = Set(invocations.map(\.name))
            let isOld = { (skill: InsightSkillInfo) in skill.modifiedAt.map { $0 < input.cutoff(days: 30) } ?? true }
            for skill in skills where !used.contains(skill.name.lowercased()) && isOld(skill) {
                let draft = InsightDraft(
                    kind: .removeSkill, key: InsightKeys.make("unused", skill.name.lowercased()), title: "Remove unused skill \(skill.name)",
                    count: 0,
                    windowDays: 30, examples: ["Not used in 30 days"])
                output.insights.append(input.insight(from: draft))
            }
        }
        output.insights.append(contentsOf: overlaps(skills: skills, input: input))
        return output
    }

    private static func uniqueSkills(_ skills: [InsightSkillInfo]) -> [InsightSkillInfo] {
        var seen: Set<String> = []
        return skills.filter { seen.insert($0.name.lowercased()).inserted }
    }

    private static func collectInvocations(input: InsightAnalysisInput, installed: Set<String>) -> [Invocation] {
        var result: [Invocation] = []
        for session in input.sessions ?? [] {
            let events = session.events.filter { $0.date >= input.cutoff(days: 30) }
            for (index, event) in events.enumerated() {
                let name: String
                switch event.kind {
                case .skillToolUse(let value): name = InsightText.skillBaseName(value)
                case .slashCommand(let value):
                    name = InsightText.skillBaseName(value)
                    guard installed.contains(name) else { continue }
                default: continue
                }
                let following = events[(index + 1)...].compactMap { next -> String? in
                    if case .prompt(let text) = next.kind { return text }
                    return nil
                }.prefix(correctionTurns)
                result.append(Invocation(name: name, date: event.date, isCorrected: following.contains(where: InsightText.containsCorrection)))
            }
        }
        return result
    }

    private static func overlaps(skills: [InsightSkillInfo], input: InsightAnalysisInput) -> [Insight] {
        var insights: [Insight] = []
        for (leftIndex, left) in skills.enumerated() {
            for right in skills[(leftIndex + 1)...] {
                let nameScore = InsightText.jaccard(InsightText.nameTokens(left.name), InsightText.nameTokens(right.name))
                let leftWords = InsightText.descriptionTokens(left.description)
                let rightWords = InsightText.descriptionTokens(right.description)
                let isDescriptionClose =
                    !leftWords.isEmpty && !rightWords.isEmpty && InsightText.jaccard(leftWords, rightWords) >= descriptionSimilarity
                guard nameScore >= nameSimilarity || isDescriptionClose else { continue }
                let names = [left.name.lowercased(), right.name.lowercased()].sorted()
                let draft = InsightDraft(
                    kind: .adjustSkill, key: InsightKeys.make("overlap", names.joined(separator: " + ")),
                    title: "Merge or split \(left.name) and \(right.name)", count: 2, windowDays: 30, examples: names, hasEstimateBasis: false)
                insights.append(input.insight(from: draft))
            }
        }
        return insights
    }
}
