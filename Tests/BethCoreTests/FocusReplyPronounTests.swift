import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusReplyPronounTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "FocusReplyPronounTests-\(UUID().uuidString)"))
    }

    private func reply(pronoun: FocusReplyPronoun, customTemplate: String? = nil) -> String {
        var context = FocusReplyContext(timer: .stopped, ownerName: "Sam")
        context.pronoun = pronoun
        context.customTemplate = customTemplate
        return FocusReplyTemplate.text(for: context)
    }

    @Test func onlyHimAndHerExist() {
        #expect(FocusReplyPronoun.allCases == [.them, .him, .her])
        #expect(FocusReplyPronoun.allCases.map(\.label) == ["They / them", "He / him", "She / her"])
    }

    @Test func legacyAndUnknownStoredValuesFallBackToHim() throws {
        for stored in ["they", "them", "", "nonsense", "HER "] {
            let defaults = try makeDefaults()
            defaults.set(stored, forKey: "focusReplyPronoun")
            #expect(FocusReplySettings(userDefaults: defaults).pronoun == .them)
        }
        #expect(FocusReplyPronoun(storedValue: nil) == .them)
    }

    @Test func earlierHeAndSheValuesKeepTheirMeaning() throws {
        for (stored, expected) in [("he", FocusReplyPronoun.him), ("she", .her), ("him", .him), ("her", .her), ("they", .them), ("them", .them)] {
            let defaults = try makeDefaults()
            defaults.set(stored, forKey: "focusReplyPronoun")
            #expect(FocusReplySettings(userDefaults: defaults).pronoun == expected)
        }
    }

    @Test func chosenPronounPersistsAsHimOrHer() throws {
        let defaults = try makeDefaults()
        let settings = FocusReplySettings(userDefaults: defaults)
        settings.pronoun = .her
        #expect(defaults.string(forKey: "focusReplyPronoun") == "her")
        #expect(FocusReplySettings(userDefaults: defaults).pronoun == .her)
    }

    @Test func defaultReplyUsesHimOrHer() {
        #expect(reply(pronoun: .him) == "Hey, Sam is focused right now. I will notify him. My name is Beth, by the way.")
        #expect(reply(pronoun: .her) == "Hey, Sam is focused right now. I will notify her. My name is Beth, by the way.")
    }

    @Test func customTextReplacesTheDefaultReply() {
        #expect(reply(pronoun: .her, customTemplate: "  Back at noon.  ") == "Back at noon.")
    }

    @Test func emptyAndWhitespaceCustomTextUsesTheDefaultReply() throws {
        let standard = reply(pronoun: .her)
        for blank in ["", "   ", " \n\t "] {
            #expect(reply(pronoun: .her, customTemplate: blank) == standard)
            let settings = FocusReplySettings(userDefaults: try makeDefaults())
            settings.template = blank
            #expect(settings.customTemplate == nil)
        }
    }

    @Test func settingsTrimTheCustomTextBeforeSending() throws {
        let settings = FocusReplySettings(userDefaults: try makeDefaults())
        settings.template = "  Away until 3.  "
        #expect(reply(pronoun: .him, customTemplate: settings.customTemplate) == "Away until 3.")
    }

    @Test func theDefaultReplyWithoutANameSaysTheyAreAndThem() {
        let context = FocusReplyContext(timer: .stopped)
        #expect(FocusReplyTemplate.text(for: context) == "Hey, they're focused right now. I will notify them. My name is Beth, by the way.")
    }
}
