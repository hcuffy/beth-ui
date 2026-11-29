import Testing

@testable import BethCore

struct MenuBarSeverityTests {
    @Test func nothingNeedingActionIsGreen() {
        #expect(MenuBarSeverity(counts: [:]).level == .green)
        #expect(MenuBarSeverity(counts: [.working: 4, .idle: 2]).level == .green)
        #expect(MenuBarSeverity(counts: [:]).accessibilityLabel == "Beth: nothing needs you")
    }

    @Test func mostSevereLevelWins() {
        #expect(MenuBarSeverity(counts: [.doneUnseen: 1]).level == .yellow)
        #expect(MenuBarSeverity(counts: [.doneUnseen: 1, .waitingForReply: 1]).level == .orange)
        #expect(MenuBarSeverity(counts: [.doneUnseen: 5, .waitingForReply: 5, .needsPermission: 1]).level == .red)
        #expect(SeverityLevel.red > SeverityLevel.orange)
    }

    @Test func intensityGrowsWithCountAndSaturates() {
        let one = MenuBarSeverity(counts: [.waitingForReply: 1]).intensity
        let two = MenuBarSeverity(counts: [.waitingForReply: 2]).intensity
        let three = MenuBarSeverity(counts: [.waitingForReply: 3]).intensity
        let ten = MenuBarSeverity(counts: [.waitingForReply: 10]).intensity
        #expect(one < two && two < three)
        #expect(three == 1 && ten == 1)
        #expect(MenuBarSeverity(counts: [.needsPermission: 1]).intensity > MenuBarSeverity(counts: [.waitingForReply: 1]).intensity)
        #expect(MenuBarSeverity(counts: [.needsPermission: 3]).intensity == 1)
    }

    @Test func labelListsEveryCount() {
        let severity = MenuBarSeverity(counts: [.needsPermission: 2, .waitingForReply: 1, .doneUnseen: 3])
        #expect(severity.accessibilityLabel == "Beth: 2 need permission, 1 waiting for a reply, 3 done")
    }
}
