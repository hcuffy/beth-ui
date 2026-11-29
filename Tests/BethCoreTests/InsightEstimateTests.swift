import Testing

@testable import BethCore

struct InsightEstimateTests {
    private let week: Double = 7 * 24 * 3600

    @Test func tableValuesApplyPerWeek() {
        #expect(InsightEstimate.minutesPerWeek(count: 9, window: week, kind: .createSkill) == 27)
        #expect(InsightEstimate.minutesPerWeek(count: 3, window: week, kind: .fixRecurringFailure) == 15)
        #expect(InsightEstimate.minutesPerWeek(count: 4, window: 4 * week, kind: .automateStep) == 3)
        #expect(InsightEstimate.minutesPerWeek(count: 3, window: 30 * 24 * 3600, kind: .adjustSkill) == 1)
    }

    @Test func noBasisGivesNil() {
        #expect(InsightEstimate.minutesPerWeek(count: 5, window: week, kind: .removeSkill) == nil)
        #expect(InsightEstimate.minutesPerWeek(count: 0, window: week, kind: .createSkill) == nil)
        #expect(InsightEstimate.minutesPerWeek(count: 5, window: 0, kind: .createSkill) == nil)
    }
}
