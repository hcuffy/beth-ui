import Foundation
import Testing

@testable import BethCore

struct SpokenAlertTests {
    private func event(_ title: String, _ status: AgentStatus) -> AttentionEvent {
        AttentionEvent(sessionId: "s", title: title, status: status, configLabel: "claude", paneId: nil)
    }

    @Test func waitingAgentSpeaksItsTitle() {
        #expect(SpokenAlert.phrase(for: event("ABC-123", .waitingForReply)) == "ABC-123 agent is waiting")
    }

    @Test func permissionAgentSaysSo() {
        #expect(SpokenAlert.phrase(for: event("ABC-123", .needsPermission)) == "ABC-123 agent needs permission")
    }

    @Test func emptyTitleFallsBack() {
        #expect(SpokenAlert.phrase(for: event("", .waitingForReply)) == "An agent is waiting")
    }

    @Test func longTitlesAreCut() {
        let phrase = SpokenAlert.phrase(for: event(String(repeating: "x", count: 100), .waitingForReply))
        #expect(phrase.count <= SpokenAlert.titleLimit + " agent is waiting".count)
    }

    @Test func offByDefaultAndQuietHoursSilence() {
        let now = Date()
        let always = QuietHours(isEnabled: true, startMinute: 0, endMinute: QuietHours.minutesPerDay - 1)
        #expect(!SpokenAlert.shouldSpeak(isEnabled: false, quietHours: QuietHours(), now: now))
        #expect(SpokenAlert.shouldSpeak(isEnabled: true, quietHours: QuietHours(), now: now))
        #expect(!SpokenAlert.shouldSpeak(isEnabled: true, quietHours: always, now: Calendar.current.startOfDay(for: now).addingTimeInterval(60)))
    }

    @Test func focusRemindersSpeakWithTheAlertToggleOffButNotInQuietHours() {
        let now = Date()
        let always = QuietHours(isEnabled: true, startMinute: 0, endMinute: QuietHours.minutesPerDay - 1)
        let quietMoment = Calendar.current.startOfDay(for: now).addingTimeInterval(60)
        #expect(!SpokenAlert.shouldSpeak(isEnabled: false, quietHours: QuietHours(), now: now))
        #expect(SpokenAlert.shouldSpeakFocusReminder(isEnabled: true, quietHours: QuietHours(), now: now))
        #expect(!SpokenAlert.shouldSpeakFocusReminder(isEnabled: true, quietHours: always, now: quietMoment))
    }

    @Test func focusRemindersStaySilentWhenTheirOwnToggleIsOff() {
        let now = Date()
        #expect(!SpokenAlert.shouldSpeakFocusReminder(isEnabled: false, quietHours: QuietHours(), now: now))
    }
}
