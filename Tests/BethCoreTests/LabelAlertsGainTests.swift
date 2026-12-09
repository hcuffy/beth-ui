import Testing

@testable import BethCore

struct LabelAlertsGainTests {
    private var rules: [LabelRule] {
        var rules = LabelRule.defaults
        rules[0].notifies = true
        return rules
    }

    @Test func alertsWhenATaskGainsTheLabel() throws {
        let before = try LabelSamples.item("ENG-1")
        let after = try LabelSamples.item("ENG-1", labels: ["blocker"])
        let alerts = LabelAlerts.alerts(for: [WorkItemChange(previous: before, current: after)], rules: rules)
        #expect(alerts.map(\.ruleName) == ["Blocker"])
    }

    @Test func alertsForANewTaskWithTheLabel() throws {
        let item = try LabelSamples.item("ENG-2", labels: ["Blocked"])
        #expect(LabelAlerts.alerts(for: [WorkItemChange(previous: nil, current: item)], rules: rules).count == 1)
    }

    @Test func staysQuietWhenTheLabelWasAlreadyThereOrHasNoAlert() throws {
        let blocked = try LabelSamples.item("ENG-3", labels: ["blocker"])
        let high = try LabelSamples.item("ENG-4", labels: ["high"])
        let changes = [WorkItemChange(previous: blocked, current: blocked), WorkItemChange(previous: nil, current: high)]
        #expect(LabelAlerts.alerts(for: changes, rules: rules).isEmpty)
    }
}
