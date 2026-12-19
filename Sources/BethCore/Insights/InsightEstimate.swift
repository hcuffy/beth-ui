import Foundation

public enum InsightEstimate {
    public static let secondsPerWeek: TimeInterval = 7 * 24 * 3600

    public static let defaultMinutesPerOccurrence: [InsightKind: Int] = [
        .createSkill: 3,
        .adjustSkill: 2,
        .automateStep: 3,
        .fixRecurringFailure: 5,
        .installApp: 2,
        .repeatedWorkflow: 4,
        .recurringCorrection: 1,
        .failureGuardrail: 5,
        .periodicCheck: 8,
    ]

    public static func minutesPerWeek(count: Int, window: TimeInterval, kind: InsightKind) -> Int? {
        guard let minutes = defaultMinutesPerOccurrence[kind], count > 0, window > 0 else { return nil }
        let weeks = window / secondsPerWeek
        return Int((Double(count) / weeks * Double(minutes)).rounded())
    }
}
