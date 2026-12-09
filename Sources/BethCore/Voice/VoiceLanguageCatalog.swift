import Foundation

public enum VoiceLanguageCatalog {
    public static let fallback = SpeechLanguage.english

    public static func options(supported: [String], selected: SpeechLanguage?, displayLocale: Locale) -> [SpeechLanguage] {
        var languages: [SpeechLanguage] = []
        for identifier in supported {
            let language = SpeechLanguage(localeIdentifier: identifier)
            if !languages.contains(language) { languages.append(language) }
        }
        if let selected, !languages.contains(selected) { languages.append(selected) }
        return languages.sorted { first, second in
            let order = first.title(in: displayLocale).localizedStandardCompare(second.title(in: displayLocale))
            return order == .orderedSame ? first.localeIdentifier < second.localeIdentifier : order == .orderedAscending
        }
    }

    public static func defaultLanguage(supported: [String], currentLocale: String) -> SpeechLanguage {
        let supportedLanguages = supported.map { SpeechLanguage(localeIdentifier: $0) }
        let current = SpeechLanguage(localeIdentifier: currentLocale)
        if supportedLanguages.contains(current) { return current }
        let sameLanguage = supportedLanguages.filter { $0.languageCode == current.languageCode }
        if sameLanguage.contains(fallback), current.languageCode == fallback.languageCode { return fallback }
        if let match = sameLanguage.min(by: { $0.localeIdentifier < $1.localeIdentifier }) { return match }
        return fallback
    }

    public static func language(forLegacyValue rawValue: String) -> SpeechLanguage? {
        VoiceLanguage(rawValue: rawValue).map(SpeechLanguage.init(legacy:))
    }
}
