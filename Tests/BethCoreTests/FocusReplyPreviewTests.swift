import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusReplyPreviewTests {
    @Test func previewUsesASampleTaskWhenNoTimerRuns() throws {
        let fixture = try FocusStoreFixture.make(storing: false)
        defer { fixture.cleanUp() }
        let preview = fixture.store.replyPreview
        #expect(preview.usesSampleTask)
        #expect(preview.text.contains("Working on Example task since 9:30"))
    }

    @Test func previewShowsTheRunningTimerExactlyAsTheReplyReadsIt() async throws {
        let fixture = try FocusStoreFixture.make(storing: false)
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        await fixture.receive("Write report")
        let preview = fixture.store.replyPreview
        var context = FocusReplyContext(timer: fixture.store.timerState, timeZone: TimeZone(identifier: "UTC") ?? .current)
        context.locale = Locale(identifier: "en_GB")
        context.includesTaskName = true
        let expected = FocusReplyTemplate.text(for: context)
        #expect(!preview.usesSampleTask)
        #expect(preview.text == expected)
        #expect(preview.text.contains("Working on Write report"))
    }

    @Test func turningTheTaskNameOffRemovesItFromThePreviewAndTheReply() async throws {
        let fixture = try FocusStoreFixture.make(storing: false)
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.settings.focusIncludesTaskName = false
        await fixture.receive("Secret project")
        #expect(!fixture.store.replyPreview.text.contains("Secret project"))
        #expect(!fixture.store.replyPreview.usesSampleTask)
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        let sent = try #require(fixture.client.posts.first)
        #expect(!sent.text.contains("Secret project"))
        #expect(sent.text.contains("focused right now."))
        #expect(sent.text.contains("I will notify them."))
    }

    @Test func taskNameIsOffAndSpokenRemindersAreOnByDefaultAndPersist() throws {
        let suite = "io.github.hcuffy.beth.tests.focus-prefs-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        #expect(!settings.focusIncludesTaskName)
        #expect(settings.focusSpeaksReminders)
        settings.focusIncludesTaskName = true
        settings.focusSpeaksReminders = false
        let reloaded = AppSettings(userDefaults: defaults)
        #expect(reloaded.focusIncludesTaskName)
        #expect(!reloaded.focusSpeaksReminders)
    }

    @Test func replyStyleSettingsPersistAndFeedThePreview() throws {
        let defaults = try #require(UserDefaults(suiteName: "FocusReplyStyleTests-\(UUID().uuidString)"))
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.focusReply.pronoun == .they)
        #expect(settings.focusReply.customTemplate == nil)
        settings.focusReply.pronoun = .she
        settings.focusReply.template = "  {subject} away.  "
        let reloaded = AppSettings(userDefaults: defaults)
        #expect(reloaded.focusReply.pronoun == .she)
        #expect(reloaded.focusReply.customTemplate == "{subject} away.")
        reloaded.focusReply.template = String(repeating: "a", count: 900)
        #expect(reloaded.focusReply.template.count == FocusReplyTemplate.maximumLength)
        reloaded.focusReply.resetTemplate()
        #expect(reloaded.focusReply.customTemplate == nil)
    }

    @Test func theTemplateOmitsTheTaskNameByDefault() {
        let context = FocusReplyContext(timer: .running(taskName: "Write report", startTime: nil), ownerName: "Sam")
        #expect(!context.includesTaskName)
        #expect(FocusReplyTemplate.text(for: context) == "Hey, Sam is focused right now. I will notify them. My name is Beth, by the way.")
    }
}

struct FocusBannerTextTests {
    @Test func fewNamesAreListed() {
        #expect(FocusBannerText.message(names: ["Ann"]) == "Waiting for your reply: Ann")
        #expect(FocusBannerText.message(names: ["Ann", "Bo", "Cy"]) == "Waiting for your reply: Ann, Bo and Cy")
    }

    @Test func manyNamesAreCapped() {
        #expect(FocusBannerText.message(names: ["A", "B", "C", "D", "E"]) == "Waiting for your reply: A, B, C and 2 others")
        #expect(FocusBannerText.message(names: ["A", "B", "C", "D"]) == "Waiting for your reply: A, B, C and 1 other")
    }

    @Test func emptyNamesGiveAPlainLine() {
        #expect(FocusBannerText.message(names: ["", "  "]) == "Waiting for your reply")
    }
}
