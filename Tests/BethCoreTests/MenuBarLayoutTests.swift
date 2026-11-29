import Testing

@testable import BethCore

struct MenuBarLayoutTests {
    private static let agentBlocks: [MenuBarBlock] = [.agentSummary, .waiting, .inbox, .mcpWidgets]

    private static func services(tasks: Bool = false, calendar: Bool = false, tmetric: Bool = false, slack: Bool = false) -> ConnectedServices {
        ConnectedServices(hasTaskSource: tasks, hasSlack: slack, hasTMetric: tmetric, hasCalendar: calendar, hasMcpServers: false)
    }

    @Test func nothingConnectedShowsOnlyAgentBlocks() {
        #expect(MenuBarLayout.blocks(for: .none) == Self.agentBlocks)
    }

    @Test(arguments: [
        (services(tasks: true), [MenuBarBlock.tasks]),
        (services(calendar: true), [MenuBarBlock.nextMeeting, .today]),
        (services(tmetric: true), [MenuBarBlock.timer]),
        (services(slack: true), [MenuBarBlock.slack]),
    ])
    func eachServiceAddsOnlyItsBlocks(services: ConnectedServices, added: [MenuBarBlock]) {
        let blocks = MenuBarLayout.blocks(for: services)
        #expect(blocks.filter { !Self.agentBlocks.contains($0) } == added)
        #expect(blocks.filter { Self.agentBlocks.contains($0) } == Self.agentBlocks)
    }

    @Test func everythingConnectedKeepsTheOrder() {
        let all = ConnectedServices(hasTaskSource: true, hasSlack: true, hasTMetric: true, hasCalendar: true, hasMcpServers: true)
        #expect(
            MenuBarLayout.blocks(for: all) == [.agentSummary, .waiting, .inbox, .tasks, .nextMeeting, .today, .timer, .slack, .mcpWidgets])
    }

    @Test func agentsComeFirst() {
        let all = ConnectedServices(hasTaskSource: true, hasSlack: true, hasTMetric: true, hasCalendar: true, hasMcpServers: true)
        for services in [ConnectedServices.none, all, Self.services(slack: true)] {
            #expect(Array(MenuBarLayout.blocks(for: services).prefix(2)) == [.agentSummary, .waiting])
        }
    }
}
