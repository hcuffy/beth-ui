import Testing
import UserNotifications

@testable import BethCore

@Suite struct CalendarNotificationActionTests {
    @Test func defaultClickOpensTheMeeting() {
        #expect(CalendarNotificationAction(identifier: UNNotificationDefaultActionIdentifier) == .open)
    }

    @Test func buttonsKeepTheirActions() {
        #expect(CalendarNotificationAction(identifier: CalendarNotificationAction.joinIdentifier) == .join)
        #expect(CalendarNotificationAction(identifier: CalendarNotificationAction.snoozeIdentifier) == .snooze)
    }

    @Test func dismissingAndUnknownActionsDoNothing() {
        #expect(CalendarNotificationAction(identifier: UNNotificationDismissActionIdentifier) == nil)
        #expect(CalendarNotificationAction(identifier: "calendar.unknown") == nil)
    }
}
