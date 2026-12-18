import Foundation
import Testing

@testable import BethCore

struct FocusSwitchDetectorTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let first = FocusTimerState.running(taskName: "Task A", startTime: Date(timeIntervalSince1970: 1_800_000_000))

    @Test func theFirstReadingIsABaselineNotASwitch() {
        #expect(FocusSwitchDetector.detect(previous: nil, current: first) == nil)
        #expect(FocusSwitchDetector.detect(previous: nil, current: .stopped) == nil)
    }

    @Test func anUnchangedReadingIsNotASwitch() {
        #expect(FocusSwitchDetector.detect(previous: first, current: first) == nil)
        #expect(FocusSwitchDetector.detect(previous: .stopped, current: .stopped) == nil)
    }

    @Test func aDifferentTaskIsASwitch() {
        let other = FocusTimerState.running(taskName: "Task B", startTime: start)
        #expect(FocusSwitchDetector.detect(previous: first, current: other) == .changedTask)
    }

    @Test func aNewStartTimeIsASwitch() {
        let restarted = FocusTimerState.running(taskName: "Task A", startTime: start.addingTimeInterval(600))
        #expect(FocusSwitchDetector.detect(previous: first, current: restarted) == .changedTask)
    }

    @Test func startingFromStoppedIsASwitch() {
        #expect(FocusSwitchDetector.detect(previous: .stopped, current: first) == .started)
    }

    @Test func stoppingWithoutANewTimerIsASwitch() {
        #expect(FocusSwitchDetector.detect(previous: first, current: .stopped) == .stopped)
    }
}

struct FocusReminderPhraseTests {
    @Test func oneNameReadsAsASentence() {
        #expect(FocusReminderPhrase.text(names: ["Ann"]) == "You're switching tasks. You haven't replied to Ann on Slack.")
    }

    @Test func severalNamesAreJoinedWithAnd() {
        #expect(
            FocusReminderPhrase.text(names: ["Ann", "Bo", "Cy"])
                == "You're switching tasks. You haven't replied to Ann, Bo and Cy on Slack.")
    }

    @Test func moreThanFiveNamesEndWithTheRemainingCount() {
        let seven = (1...7).map { "P\($0)" }
        #expect(FocusReminderPhrase.text(names: seven)?.contains("P1, P2, P3, P4, P5 and 2 others on Slack.") == true)
        let six = (1...6).map { "P\($0)" }
        #expect(FocusReminderPhrase.text(names: six)?.contains("P5 and 1 other on Slack.") == true)
    }

    @Test func namesAreSanitizedAndCapped() {
        let phrase = FocusReminderPhrase.text(names: ["Ann\n\u{0007}Example", String(repeating: "z", count: 100)])
        #expect(phrase?.contains("Ann Example and ") == true)
        #expect(phrase?.contains(String(repeating: "z", count: 41)) == false)
        #expect(FocusReminderPhrase.text(names: []) == nil)
        #expect(FocusReminderPhrase.text(names: [" "]) == nil)
    }
}
