import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusInboxTests {
    private func entries(_ pending: [FocusPendingEntry]) -> [InboxEntry] {
        InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], focusPending: pending))
    }

    @Test func eachPendingDirectMessageIsOneInboxEntry() {
        let built = entries([FocusFixtures.entry(), FocusFixtures.entry(channel: "D000B", incoming: "1800000070.000100")])
        #expect(built.map(\.reason) == [.focusPending, .focusPending])
        #expect(Set(built.map(\.id)) == ["focus:D000A", "focus:D000B"])
        #expect(InboxSummary.sections(built).map(\.group) == [.focusReplies])
        #expect(InboxSummary.line(built) == "Inbox: 2 waiting for your reply")
    }

    @Test func selectingOrOpeningNeverMarksAPendingEntrySeen() throws {
        let store = InboxStore(now: { InboxFixtures.base })
        let built = entries([FocusFixtures.entry()])
        store.markSeen(built)
        store.markSeen(try #require(built.first))
        #expect(store.unseen(built) == built)
        #expect(!store.isSeen(try #require(built.first)))
    }

    @Test func doneAndSnoozeDoNotRemoveAPendingEntry() throws {
        let store = InboxStore(now: { InboxFixtures.base })
        let built = entries([FocusFixtures.entry()])
        let entry = try #require(built.first)
        store.markDone(entry)
        store.snooze(entry, until: InboxFixtures.base.addingTimeInterval(3600))
        #expect(store.visible(built) == built)
        #expect(store.records.isEmpty)
    }

    @Test func theEntryOpensInSlackAndIsFoundBySenderName() throws {
        let built = entries([FocusFixtures.entry()])
        let entry = try #require(built.first)
        #expect(InboxPrimaryAction(entry) == .open)
        #expect(InboxFilter.filtered(built, matching: "ann").count == 1)
        #expect(InboxFilter.filtered(built, matching: "nobody").isEmpty)
        #expect(AlertArea(content: entry.content) == .slack)
    }

    @Test func theEntryLeavesWhenTheStoreClearsIt() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(entries(fixture.store.pendingEntries).count == 1)
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.store.poll()
        #expect(entries(fixture.store.pendingEntries).isEmpty)
    }

    @Test func theSlackLinkNeedsTheTeamFromTheAccount() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let entry = FocusFixtures.entry()
        #expect(fixture.store.link(for: entry) == nil)
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        await fixture.store.poll()
        #expect(fixture.store.link(for: entry)?.absoluteString == "slack://channel?team=T000&id=D000A")
    }
}
