import Testing

@testable import BethCore

struct InboxPrimaryActionTests {
    private typealias Fixtures = InboxFixtures

    private func actions(_ sources: InboxSources) -> [InboxPrimaryAction] {
        InboxBuilder.entries(sources).map(InboxPrimaryAction.init)
    }

    @Test func agentRowsJump() {
        #expect(actions(InboxSources(agents: [Fixtures.agent(status: .waitingForReply)], workItems: [], slackItems: [])) == [.jump])
    }

    @Test func issueRowsStart() {
        let item = Fixtures.workItem(kind: .issue)
        let sources = InboxSources(agents: [], workItems: [item], slackItems: [], newIssueIds: [item.id])
        #expect(actions(sources) == [.start])
        #expect(InboxPrimaryAction.start.title == "Start")
    }

    @Test func otherRowsOpen() {
        let sources = InboxSources(
            agents: [], workItems: [Fixtures.workItem(kind: .reviewRequest)], slackItems: [Fixtures.mention()])
        #expect(actions(sources) == [.open, .open])
        #expect(InboxPrimaryAction.open.title == "Open")
    }
}
