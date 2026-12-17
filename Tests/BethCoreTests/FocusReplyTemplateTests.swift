import Foundation
import Testing

@testable import BethCore

struct FocusReplyTemplateTests {
    private let utc = TimeZone(identifier: "UTC") ?? .current
    private let start = Date(timeIntervalSince1970: 1_799_884_800 + 9 * 3600 + 5 * 60)

    private func text(_ timer: FocusTimerState, owner: String? = "Henry", zone: TimeZone? = nil) -> String {
        FocusReplyTemplate.text(for: FocusReplyContext(timer: timer, ownerName: owner, timeZone: zone ?? utc))
    }

    @Test func runningTimerNamesTheTaskAndTheStartTime() {
        let reply = text(.running(taskName: "Write report", startTime: start))
        #expect(
            reply
                == "Hey, Henry's currently focused right now, working on Write report since 09:05. My name is Beth, by the way. I will notify them before they switch to their next task."
        )
    }

    @Test func runningTimerWithoutStartTimeLeavesOutTheTime() {
        let reply = text(.running(taskName: "Write report", startTime: nil))
        #expect(reply.contains("working on Write report."))
        #expect(!reply.contains("since"))
    }

    @Test func noTimerGivesTheGenericReply() {
        #expect(
            text(.stopped)
                == "Hey, Henry's currently focused right now. My name is Beth, by the way. I will notify them before they switch to their next task."
        )
    }

    @Test func missingOwnerNameUsesNeutralWording() {
        #expect(text(.stopped, owner: nil).hasPrefix("Hey, they're currently focused right now."))
        #expect(text(.stopped, owner: "  ").hasPrefix("Hey, they're currently focused right now."))
    }

    @Test func taskNameIsSanitizedEscapedAndCapped() {
        let hostile = "Fix <!channel> & \u{0007}more\nlines " + String(repeating: "x", count: 200)
        let reply = text(.running(taskName: hostile, startTime: nil))
        #expect(reply.contains("Fix &lt;!channel&gt; &amp; more lines "))
        #expect(!reply.contains("<!channel>"))
        #expect(!reply.contains("\n"))
        #expect(!reply.contains("\u{0007}"))
        let name = reply.components(separatedBy: "working on ")[1].components(separatedBy: ". My name")[0]
        #expect(name.unicodeScalars.filter { $0 == "x" }.count < 200)
    }

    @Test func taskNameStopsAtEightyCharacters() {
        let reply = text(.running(taskName: String(repeating: "a", count: 120), startTime: nil))
        #expect(reply.contains("working on " + String(repeating: "a", count: 80) + "."))
    }

    @Test func emptyTaskNameFallsBackToTheGenericReply() {
        #expect(text(.running(taskName: " \n ", startTime: start)) == text(.stopped))
    }

    @Test func startTimeUsesTheGivenTimeZone() throws {
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        let reply = text(.running(taskName: "Task", startTime: start), zone: berlin)
        #expect(reply.contains("since 10:05"))
    }

    @Test func aPlaceholderTaskNameUsesTheProjectName() {
        let timer = TMetricTimer(taskName: TMetricTimerParser.placeholderTaskName, projectName: "Example project", startTime: nil)
        #expect(FocusTimerState(timer: timer) == .running(taskName: "Example project", startTime: nil))
        let plain = TMetricTimer(taskName: "Real task", projectName: "Example project", startTime: nil)
        #expect(FocusTimerState(timer: plain) == .running(taskName: "Real task", startTime: nil))
    }
}
