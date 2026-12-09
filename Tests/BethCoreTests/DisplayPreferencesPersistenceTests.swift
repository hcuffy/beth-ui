import Foundation
import Testing

@testable import BethCore

@MainActor
struct DisplayPreferencesPersistenceTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "display-preferences-\(UUID().uuidString)"))
    }

    @Test func defaultsFollowTheSystemAtTheOldFontSize() throws {
        let preferences = DisplayPreferences(userDefaults: try makeDefaults())
        #expect(preferences.terminalAppearance == .system)
        #expect(preferences.terminalFontSize == 12)
        #expect(preferences.chosenVoiceLanguage == nil)
    }

    @Test func terminalSettingsPersist() throws {
        let defaults = try makeDefaults()
        let preferences = DisplayPreferences(userDefaults: defaults)
        preferences.terminalAppearance = .light
        preferences.terminalFontSize = 16
        let reloaded = DisplayPreferences(userDefaults: defaults)
        #expect(reloaded.terminalAppearance == .light)
        #expect(reloaded.terminalFontSize == 16)
    }

    @Test func fontSizeIsClampedWhenSetAndWhenLoaded() throws {
        let defaults = try makeDefaults()
        let preferences = DisplayPreferences(userDefaults: defaults)
        preferences.terminalFontSize = 100
        #expect(preferences.terminalFontSize == 24)
        preferences.terminalFontSize = 1
        #expect(preferences.terminalFontSize == 9)
        defaults.set(500, forKey: "terminalFontSize")
        #expect(DisplayPreferences(userDefaults: defaults).terminalFontSize == 24)
    }

    @Test func unknownAppearanceFallsBackToSystem() throws {
        let defaults = try makeDefaults()
        defaults.set("sepia", forKey: "terminalAppearance")
        #expect(DisplayPreferences(userDefaults: defaults).terminalAppearance == .system)
    }

    @Test func styleFollowsTheSystemOnlyWhenAsked() throws {
        let preferences = DisplayPreferences(userDefaults: try makeDefaults())
        #expect(preferences.terminalStyle(systemIsDark: false).palette == .light)
        preferences.terminalAppearance = .dark
        #expect(preferences.terminalStyle(systemIsDark: false).palette == .dark)
    }

    @Test func legacyVoiceLanguageIsMigrated() throws {
        let defaults = try makeDefaults()
        defaults.set("german", forKey: "voiceLanguage")
        let preferences = DisplayPreferences(userDefaults: defaults)
        #expect(preferences.voiceLanguage(supported: ["en_US"], currentLocale: "en_US") == .german)
        #expect(defaults.string(forKey: "voiceLocaleIdentifier") == "de-DE")
        #expect(defaults.string(forKey: "voiceLanguage") == "german")
    }

    @Test func newChoiceBeatsTheLegacyValue() throws {
        let defaults = try makeDefaults()
        defaults.set("german", forKey: "voiceLanguage")
        let preferences = DisplayPreferences(userDefaults: defaults)
        preferences.chooseVoiceLanguage(SpeechLanguage(localeIdentifier: "fr_FR"))
        let reloaded = DisplayPreferences(userDefaults: defaults)
        #expect(reloaded.voiceLanguage(supported: [], currentLocale: "en_US").localeIdentifier == "fr-FR")
    }

    @Test func noChoiceUsesTheCurrentLocaleWhenSupported() throws {
        let preferences = DisplayPreferences(userDefaults: try makeDefaults())
        #expect(preferences.voiceLanguage(supported: ["en_US", "de_DE"], currentLocale: "de_DE") == .german)
        #expect(preferences.voiceLanguage(supported: ["en_US"], currentLocale: "de_DE") == .english)
    }
}
