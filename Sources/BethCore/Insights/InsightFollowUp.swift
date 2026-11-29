import Foundation

public enum InsightFollowUp {
    public static let windowLength: TimeInterval = 7 * 24 * 3600
    public static let noChangeText = "No change, consider adjusting."

    public static func countBefore(for insight: Insight, occurrences: [String: [Date]], now: Date) -> Int {
        if let dates = occurrences[insight.signalKey] {
            return count(dates, in: DateInterval(start: now - windowLength, end: now))
        }
        let window = insight.evidence.window.duration
        guard window > 0 else { return insight.evidence.count }
        return Int((Double(insight.evidence.count) * windowLength / window).rounded())
    }

    public static func outcome(for acceptance: InsightAcceptance, dates: [Date]) -> InsightOutcome {
        let window = DateInterval(start: acceptance.acceptedAt, duration: windowLength)
        return InsightOutcome(countBefore: acceptance.countBefore, countAfter: count(dates, in: window), window: window)
    }

    public static func isDue(_ acceptance: InsightAcceptance, now: Date) -> Bool {
        now.timeIntervalSince(acceptance.acceptedAt) >= windowLength
    }

    public static func checkDate(for acceptance: InsightAcceptance) -> Date {
        acceptance.acceptedAt.addingTimeInterval(windowLength)
    }

    public static func outcomeText(_ outcome: InsightOutcome) -> String {
        guard outcome.countAfter < outcome.countBefore else { return noChangeText }
        return "Before \(outcome.countBefore)/week, after \(outcome.countAfter)/week"
    }

    private static func count(_ dates: [Date], in interval: DateInterval) -> Int {
        dates.filter { interval.contains($0) }.count
    }
}
