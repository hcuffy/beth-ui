import Foundation
import Testing

@testable import BethCore

struct VoiceLanguageCatalogLookupTests {
    private static let supported = ["en_US", "de_DE", "fr_FR", "en_GB", "de_AT"]

    @Test func localeSeparatorsAndVariantsAreNormalized() {
        #expect(SpeechLanguage(localeIdentifier: "en_US").localeIdentifier == "en-US")
        #expect(SpeechLanguage(localeIdentifier: "de_DE@calendar=gregorian").localeIdentifier == "de-DE")
        #expect(SpeechLanguage(localeIdentifier: "en_US") == SpeechLanguage(localeIdentifier: "en-us"))
    }

    @Test func legacyRawValuesMapToTheOldLocales() {
        #expect(VoiceLanguageCatalog.language(forLegacyValue: "english") == SpeechLanguage(localeIdentifier: "en-US"))
        #expect(VoiceLanguageCatalog.language(forLegacyValue: "german") == SpeechLanguage(localeIdentifier: "de-DE"))
        #expect(VoiceLanguageCatalog.language(forLegacyValue: "klingon") == nil)
    }

    @Test func namesAreLocalizedAndSorted() {
        let locale = Locale(identifier: "en_US")
        let options = VoiceLanguageCatalog.options(supported: Self.supported + ["en_US"], selected: nil, displayLocale: locale)
        #expect(options.count == 5)
        #expect(options.first?.title(in: locale) == "English (United Kingdom)")
        #expect(SpeechLanguage.german.title(in: locale) == "German (Germany)")
        #expect(SpeechLanguage.german.title(in: Locale(identifier: "de_DE")) == "Deutsch (Deutschland)")
        let titles = options.map { $0.title(in: locale) }
        #expect(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func aSelectedLanguageThatIsNotSupportedStaysInTheList() {
        let selected = SpeechLanguage(localeIdentifier: "ja-JP")
        let options = VoiceLanguageCatalog.options(supported: ["en_US"], selected: selected, displayLocale: Locale(identifier: "en_US"))
        #expect(options.contains(selected))
    }

    @Test func defaultIsTheCurrentLocaleWhenSupported() {
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: Self.supported, currentLocale: "de_DE") == .german)
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: Self.supported, currentLocale: "fr_FR").localeIdentifier == "fr-FR")
    }

    @Test func defaultFallsBackToTheSameLanguageThenEnglish() {
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: Self.supported, currentLocale: "en_DE") == .english)
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: Self.supported, currentLocale: "de_CH").localeIdentifier == "de-AT")
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: Self.supported, currentLocale: "ja_JP") == .english)
        #expect(VoiceLanguageCatalog.defaultLanguage(supported: [], currentLocale: "de_DE") == .english)
    }
}
