import Testing

@testable import BethCore

@Suite struct ViewFiltersSectionTests {
    @Test func eachSectionKeepsItsOwnTextAndClearTouchesOnlyOne() {
        var filters = ViewFilters()
        filters.set("alpha", for: .inbox)
        filters.set("beta", for: .tasks)
        filters.set("gamma", for: .mcp)
        filters.set("delta", for: .plugins)
        #expect([filters.inbox, filters.tasks, filters.mcp, filters.plugins] == ["alpha", "beta", "gamma", "delta"])
        filters.clear(.tasks)
        #expect([filters.inbox, filters.tasks, filters.mcp, filters.plugins] == ["alpha", "", "gamma", "delta"])
    }
}
