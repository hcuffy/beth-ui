import Foundation
import Testing

@testable import BethCore

struct ReminderSchedulerTests {
    private let now = CalendarFixtures.reference
    private let lead: TimeInterval = 300

    private func plan(_ scheduler: inout ReminderScheduler, _ events: [CalendarEvent], at date: Date) -> ReminderPlan {
        scheduler.plan(ReminderPlanRequest(events: events, now: date, leadTime: lead))
    }

    @Test func remindsOnceInsideLeadWindow() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 290)
        #expect(plan(&scheduler, [event], at: now).reminders == [ReminderDecision(event: event, kind: .upcoming)])
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(30)).reminders.isEmpty)
    }

    @Test func doesNotRemindBeforeLeadWindow() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 600)
        #expect(plan(&scheduler, [event], at: now).reminders.isEmpty)
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(301)).reminders.count == 1)
    }

    @Test func startingNowIsNotRepeatedAfterUpcoming() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 200)
        _ = plan(&scheduler, [event], at: now)
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(250)).reminders.isEmpty)
    }

    @Test func movedEventGetsNewReminderAndOldIsWithdrawn() {
        var scheduler = ReminderScheduler()
        let original = CalendarFixtures.event("a", startingIn: 200)
        _ = plan(&scheduler, [original], at: now)
        let moved = CalendarFixtures.event("a", startingIn: 1500)
        let early = plan(&scheduler, [moved], at: now.addingTimeInterval(60))
        #expect(early.reminders.isEmpty)
        #expect(early.withdrawnKeys == [original.occurrenceKey])
        let later = plan(&scheduler, [moved], at: now.addingTimeInterval(1300))
        #expect(later.reminders == [ReminderDecision(event: moved, kind: .upcoming)])
    }

    @Test func cancelledEventIsWithdrawnAndNotPosted() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 200)
        _ = plan(&scheduler, [event], at: now)
        let result = plan(&scheduler, [], at: now.addingTimeInterval(60))
        #expect(result.withdrawnKeys == [event.occurrenceKey])
        let neverPosted = CalendarFixtures.event("b", startingIn: 4000)
        #expect(plan(&scheduler, [], at: now.addingTimeInterval(4000)).reminders.isEmpty)
        #expect(neverPosted.occurrenceKey != event.occurrenceKey)
    }

    @Test func wakeSkipsMeetingsStartedMoreThanFiveMinutesAgo() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: -301)
        #expect(plan(&scheduler, [event], at: now).reminders.isEmpty)
    }

    @Test func wakeShowsStartingNowWithinFiveMinutes() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: -120)
        #expect(plan(&scheduler, [event], at: now).reminders == [ReminderDecision(event: event, kind: .startingNow)])
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(10)).reminders.isEmpty)
    }

    @Test func endedEventsAreSkipped() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: -100, duration: 60)
        #expect(plan(&scheduler, [event], at: now).reminders.isEmpty)
    }

    @Test func duplicateOccurrencesPostOnce() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 100)
        #expect(plan(&scheduler, [event, event], at: now).reminders.count == 1)
    }

    @Test func recurringOccurrencesAreIndependent() {
        var scheduler = ReminderScheduler()
        let first = CalendarFixtures.event("series", startingIn: 100)
        let second = CalendarFixtures.event("series", startingIn: 100 + 86400)
        #expect(plan(&scheduler, [first, second], at: now).reminders.map(\.event) == [first])
        #expect(plan(&scheduler, [first, second], at: now.addingTimeInterval(86400)).reminders.map(\.event) == [second])
    }

    @Test func snoozeRepostsAfterInterval() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 200)
        _ = plan(&scheduler, [event], at: now)
        scheduler.snooze(key: event.occurrenceKey, until: now.addingTimeInterval(90))
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(60)).reminders.isEmpty)
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(95)).reminders == [ReminderDecision(event: event, kind: .upcoming)])
        #expect(plan(&scheduler, [event], at: now.addingTimeInterval(125)).reminders.isEmpty)
    }

    @Test func snoozeAfterStartPostsStartingNow() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 20)
        _ = plan(&scheduler, [event], at: now)
        scheduler.snooze(key: event.occurrenceKey, until: now.addingTimeInterval(60))
        let result = plan(&scheduler, [event], at: now.addingTimeInterval(61))
        #expect(result.reminders == [ReminderDecision(event: event, kind: .startingNow)])
    }

    @Test func resetForgetsPostedReminders() {
        var scheduler = ReminderScheduler()
        let event = CalendarFixtures.event("a", startingIn: 100)
        _ = plan(&scheduler, [event], at: now)
        scheduler.reset()
        #expect(plan(&scheduler, [event], at: now).reminders.count == 1)
    }
}
