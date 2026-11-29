import Foundation

extension InsightStore {
    public func markDone(id: String) {
        guard let insight = insights.first(where: { $0.id == id }) else { return }
        let countBefore = InsightFollowUp.countBefore(for: insight, occurrences: occurrences, now: clock())
        markDone(id: id, countBefore: countBefore)
    }

    func applyFollowUps(now: Date) {
        for insight in insights {
            guard case .accepted(let acceptance) = insight.status, InsightFollowUp.isDue(acceptance, now: now),
                let dates = occurrences[insight.signalKey]
            else { continue }
            recordOutcome(id: insight.id, outcome: InsightFollowUp.outcome(for: acceptance, dates: dates))
        }
    }
}
