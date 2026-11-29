import Foundation

enum InsightFailureSignals {
    static let minimumFailures = 3
    static let minimumRepeats = 5

    static func detect(input: InsightAnalysisInput) -> InsightSignalOutput {
        let recentStart = input.cutoff(days: 7)
        var output = InsightSignalOutput()
        var failureDates: [String: [Date]] = [:]
        var failureTitles: [String: String] = [:]
        var errorDates: [String: [Date]] = [:]
        var errorRepeats: [String: [String: Int]] = [:]
        var errorLines: [String: String] = [:]
        for (sessionId, event) in input.keyedEvents() {
            switch event.kind {
            case .commandFailure(let failure):
                let label = failure.words.joined(separator: " ")
                let key = InsightKeys.make("failure", "\(label) | \(failure.step)")
                failureDates[key, default: []].append(event.date)
                failureTitles[key] = "Fix recurring failure: \(label), step \(failure.step)"
            case .errorResult(let line):
                let key = InsightKeys.make("error", line)
                errorDates[key, default: []].append(event.date)
                errorLines[key] = line
                if event.date >= recentStart { errorRepeats[key, default: [:]][sessionId, default: 0] += 1 }
            default:
                break
            }
        }
        for (key, dates) in failureDates {
            output.occurrences[key] = dates
            let recent = dates.filter { $0 >= recentStart }
            guard recent.count >= minimumFailures else { continue }
            let title = failureTitles[key] ?? key
            let draft = InsightDraft(
                kind: .fixRecurringFailure, key: key, title: title, count: recent.count, windowDays: 7, examples: [title])
            output.insights.append(input.insight(from: draft))
        }
        for (key, dates) in errorDates {
            output.occurrences[key] = dates
            let repeats = errorRepeats[key]?.values.max() ?? 0
            guard repeats >= minimumRepeats else { continue }
            let line = InsightText.label(errorLines[key] ?? key)
            let draft = InsightDraft(
                kind: .fixRecurringFailure, key: key, title: "Fix repeated error: \(line)", count: repeats, windowDays: 7, examples: [line])
            output.insights.append(input.insight(from: draft))
        }
        return output
    }
}
