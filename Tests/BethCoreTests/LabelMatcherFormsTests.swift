import Foundation
import Testing

@testable import BethCore

struct LabelMatcherFormsTests {
    private let high = LabelRule(name: "High", color: .orange, aliases: ["p1"])

    @Test(arguments: ["High", "high ", "priority::high", "priority/High", "Priority: High", "priority-high", "P1"])
    func commonSpellingsMatch(label: String) {
        #expect(LabelMatcher.matches(high, label: label))
    }

    @Test(arguments: ["highlight", "not high", "", "priority"])
    func otherLabelsDoNotMatch(label: String) {
        #expect(!LabelMatcher.matches(high, label: label))
    }

    @Test func linearPriorityAndStateCount() throws {
        var item = try LabelSamples.item("ENG-1")
        item.priority = "Urgent"
        item.state = "Blocked"
        let names = LabelMatcher.rules(for: item, in: LabelRule.defaults).map(\.name)
        #expect(names == ["Blocker", "Critical"])
        #expect(LabelChips.chips(for: item, rules: LabelRule.defaults).map(\.text) == ["Blocked", "Urgent"])
    }
}

enum LabelSamples {
    static func item(_ identifier: String, labels: [String] = []) throws -> WorkItem {
        let url = try #require(URL(string: "https://example.com/\(identifier)"))
        var item = WorkItem(source: .linear, kind: .issue, identifier: identifier, title: identifier, url: url)
        item.labels = labels
        return item
    }
}
