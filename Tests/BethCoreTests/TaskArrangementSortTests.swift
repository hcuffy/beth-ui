import Foundation
import Testing

@testable import BethCore

struct TaskArrangementSortTests {
    private func items() throws -> [WorkItem] {
        var first = try LabelSamples.item("ENG-1", labels: ["low"])
        first.projectPath = "beta"
        first.updatedAt = Date(timeIntervalSince1970: 300)
        first.createdAt = Date(timeIntervalSince1970: 10)
        first.assignedAt = Date(timeIntervalSince1970: 20)
        var second = try LabelSamples.item("ENG-2", labels: ["blocker"])
        second.projectPath = "alpha"
        second.updatedAt = Date(timeIntervalSince1970: 200)
        second.createdAt = Date(timeIntervalSince1970: 30)
        second.assignedAt = Date(timeIntervalSince1970: 15)
        return [first, second]
    }

    private func order(_ sort: TaskSort, isReversed: Bool = false) throws -> [String] {
        let arrangement = TaskArrangement(sort: sort, isReversed: isReversed, rules: LabelRule.defaults)
        return arrangement.sections(of: try items()).flatMap(\.items).map(\.identifier)
    }

    @Test func sortsByEachField() throws {
        #expect(try order(.updated) == ["ENG-1", "ENG-2"])
        #expect(try order(.created) == ["ENG-2", "ENG-1"])
        #expect(try order(.assigned) == ["ENG-1", "ENG-2"])
        #expect(try order(.priority) == ["ENG-2", "ENG-1"])
        #expect(try order(.priority, isReversed: true) == ["ENG-1", "ENG-2"])
    }

    @Test func projectAndConnectionBecomeSections() throws {
        let byProject = TaskArrangement(sort: .project, isReversed: false, rules: []).sections(of: try items())
        #expect(byProject.map(\.title) == ["alpha", "beta"])
        let byConnection = TaskArrangement(sort: .connection, isReversed: false, rules: []).sections(of: try items())
        #expect(byConnection.map(\.title) == ["Linear"])
    }

    @Test func filtersCombineAcrossCategories() throws {
        var filter = TaskFilter()
        let rules = LabelRule.defaults
        filter.labels = [.rule(rules[0].id)]
        #expect(filter.apply(to: try items(), rules: rules).map(\.identifier) == ["ENG-2"])
        filter.projects = ["beta"]
        #expect(filter.apply(to: try items(), rules: rules).isEmpty)
    }
}
