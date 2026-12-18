import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusDeferTests {
    private func waitingFixture() async throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make()
        fixture.client.configure { $0.channels = [FocusFixtures.channel(), FocusFixtures.channel("D000B", user: "U000B")] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        await fixture.receive("Task A")
        return fixture
    }

    @Test func theFirstReadingIsOnlyABaseline() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        #expect(fixture.reminders.items.isEmpty)
        #expect(!fixture.store.showsReminder)
    }

    @Test func aTaskSwitchSpeaksTheWaitingNamesAndShowsTheBanner() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        await fixture.receive("Task B")
        #expect(fixture.reminders.items.map(\.phrase) == ["You're switching tasks. You haven't replied to Ann Example on Slack."])
        #expect(fixture.store.showsReminder)
        #expect(fixture.store.pendingEntries.first?.lastNudgedAt == FocusFixtures.started)
    }

    @Test func laterSilencesTheReminderUntilTheNextSwitchButKeepsTheItems() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        await fixture.receive("Task B")
        fixture.store.deferReminder()
        #expect(!fixture.store.showsReminder)
        #expect(fixture.store.pendingEntries.count == 1)
        await fixture.receive("Task B")
        await fixture.store.poll()
        #expect(fixture.reminders.items.count == 1)
        await fixture.receive("Task C")
        #expect(fixture.reminders.items.count == 2)
        #expect(fixture.store.showsReminder)
    }

    @Test func stoppingTheTimerCountsAsASwitch() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        await fixture.store.receive(.stopped)
        #expect(fixture.reminders.items.count == 1)
        await fixture.receive("Task A")
        #expect(fixture.reminders.items.count == 2)
    }

    @Test func aFailedReadIsNotASwitch() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        await fixture.store.receive(.unavailable("TMetric did not answer"))
        await fixture.receive("Task A")
        #expect(fixture.reminders.items.isEmpty)
    }

    @Test func aReplyClearsTheEntryBeforeTheReminder() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.receive("Task B")
        #expect(fixture.reminders.items.isEmpty)
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(!fixture.store.showsReminder)
    }

    @Test func onlyThePeopleStillWaitingAreNamed() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000055.000100", in: "D000B", from: "U000B")
        await fixture.store.poll()
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.receive("Task B")
        #expect(fixture.reminders.items.first?.names == ["Bo Example"])
    }

    @Test func turningFocusOnStartsANewBaseline() async throws {
        let fixture = try await waitingFixture()
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(false)
        fixture.store.setEnabled(true)
        await fixture.receive("Task Z")
        #expect(fixture.reminders.items.isEmpty)
    }
}
