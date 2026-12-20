import Foundation
import Testing

@testable import BethCore

struct FocusReplyTemplateTests {
    private let utc = TimeZone(identifier: "UTC") ?? .current
    private let start = Date(timeIntervalSince1970: 1_799_884_800 + 9 * 3600 + 5 * 60)

    private func text(_ timer: FocusTimerState, owner: String? = "Alex", zone: TimeZone? = nil) -> String {
        var context = FocusReplyContext(timer: timer, ownerName: owner, timeZone: zone ?? utc)
        context.locale = Locale(identifier: "en_GB")
        context.pronoun = .he
        context.includesTaskName = true
        return FocusReplyTemplate.text(for: context)
    }

    @Test func runningTimerNamesTheTaskAndTheStartTime() {
        let reply = text(.running(taskName: "Write report", startTime: start))
        #expect(
            reply
                == "Hey, Alex is focused right now. Working on Write report since 9:05. I will notify him. My name is Beth, by the way."
        )
    }

    @Test func runningTimerWithoutStartTimeLeavesOutTheTime() {
        let reply = text(.running(taskName: "Write report", startTime: nil))
        #expect(reply.contains("Working on Write report. I will notify him."))
        #expect(!reply.contains("since"))
    }

    @Test func noTimerGivesTheGenericReply() {
        #expect(
            text(.stopped)
                == "Hey, Alex is focused right now. I will notify him. My name is Beth, by the way."
        )
    }

    @Test func missingOwnerNameUsesThePronoun() {
        #expect(text(.stopped, owner: nil).hasPrefix("Hey, he's focused right now."))
        #expect(text(.stopped, owner: "  ").hasPrefix("Hey, he's focused right now."))
    }

    @Test func eachPronounFillsSubjectAndObject() {
        for (pronoun, subject, object) in [(FocusReplyPronoun.they, "they're", "them"), (.he, "he's", "him"), (.she, "she's", "her")] {
            var context = FocusReplyContext(timer: .stopped)
            context.pronoun = pronoun
            #expect(
                FocusReplyTemplate.text(for: context) == "Hey, \(subject) focused right now. I will notify \(object). My name is Beth, by the way.")
        }
    }

    @Test func theDefaultPronounIsNeutral() {
        let reply = FocusReplyTemplate.text(for: FocusReplyContext(timer: .stopped))
        #expect(reply.contains("they're") && reply.contains("notify them"))
    }

    @Test func aCustomTemplateFillsPlaceholdersInOnePass() {
        var context = FocusReplyContext(timer: .running(taskName: "Task", startTime: nil), ownerName: "{object}")
        context.includesTaskName = true
        context.customTemplate = "{subject} busy.{activity} Ping {object} later & <soon>."
        let reply = FocusReplyTemplate.text(for: context)
        #expect(reply == "{object} is busy. Working on Task. Ping them later &amp; &lt;soon&gt;.")
    }

    @Test func aBlankCustomTemplateFallsBackToTheDefault() {
        var context = FocusReplyContext(timer: .stopped)
        let standard = FocusReplyTemplate.text(for: context)
        context.customTemplate = " \n "
        #expect(FocusReplyTemplate.text(for: context) == standard)
    }

    @Test func unknownPlaceholdersStayAsTyped() {
        var context = FocusReplyContext(timer: .stopped)
        context.customTemplate = "Back {soon} {"
        #expect(FocusReplyTemplate.text(for: context) == "Back {soon} {")
    }

    @Test func taskNameIsSanitizedEscapedAndCapped() {
        let hostile = "Fix <!channel> & \u{0007}more\nlines " + String(repeating: "x", count: 200)
        let reply = text(.running(taskName: hostile, startTime: nil))
        #expect(reply.contains("Fix &lt;!channel&gt; &amp; more lines "))
        #expect(!reply.contains("<!channel>"))
        #expect(!reply.contains("\n"))
        #expect(!reply.contains("\u{0007}"))
        let name = reply.components(separatedBy: "Working on ")[1].components(separatedBy: ". I will notify him")[0]
        #expect(name.unicodeScalars.filter { $0 == "x" }.count < 200)
    }

    @Test func taskNameStopsAtEightyCharacters() {
        let reply = text(.running(taskName: String(repeating: "a", count: 120), startTime: nil))
        #expect(reply.contains("Working on " + String(repeating: "a", count: 80) + ". I will"))
    }

    @Test func emptyTaskNameFallsBackToTheGenericReply() {
        #expect(text(.running(taskName: " \n ", startTime: start)) == text(.stopped))
    }

    @Test func startTimeUsesTheGivenTimeZone() throws {
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        let reply = text(.running(taskName: "Task", startTime: start), zone: berlin)
        #expect(reply.contains("since 10:05"))
    }

    @Test func startTimeFollowsTheLocale() {
        var context = FocusReplyContext(timer: .running(taskName: "Task", startTime: start), timeZone: utc)
        context.includesTaskName = true
        context.locale = Locale(identifier: "en_US")
        #expect(FocusReplyTemplate.text(for: context).contains("since 9:05\u{202F}AM."))
        context.locale = Locale(identifier: "de_DE")
        #expect(FocusReplyTemplate.text(for: context).contains("since 9:05."))
    }

    @Test func aPlaceholderTaskNameUsesTheProjectName() {
        let timer = TMetricTimer(taskName: TMetricTimerParser.placeholderTaskName, projectName: "Example project", startTime: nil)
        #expect(FocusTimerState(timer: timer) == .running(taskName: "Example project", startTime: nil))
        let plain = TMetricTimer(taskName: "Real task", projectName: "Example project", startTime: nil)
        #expect(FocusTimerState(timer: plain) == .running(taskName: "Real task", startTime: nil))
    }
}
