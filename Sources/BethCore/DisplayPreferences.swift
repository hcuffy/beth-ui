import Foundation
import Observation

@MainActor
@Observable
public final class DisplayPreferences {
    private static let terminalAppearanceKey = "terminalAppearance"
    private static let terminalFontSizeKey = "terminalFontSize"
    private static let voiceLocaleKey = "voiceLocaleIdentifier"
    private static let legacyVoiceLanguageKey = "voiceLanguage"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var terminalAppearance: TerminalAppearance {
        didSet { userDefaults.set(terminalAppearance.rawValue, forKey: Self.terminalAppearanceKey) }
    }

    public var terminalFontSize: Double {
        didSet {
            let clamped = TerminalStyle.clamped(terminalFontSize)
            if clamped != terminalFontSize {
                terminalFontSize = clamped
                return
            }
            userDefaults.set(clamped, forKey: Self.terminalFontSizeKey)
        }
    }

    public private(set) var chosenVoiceLanguage: SpeechLanguage?

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        terminalAppearance = userDefaults.string(forKey: Self.terminalAppearanceKey).flatMap(TerminalAppearance.init(rawValue:)) ?? .system
        terminalFontSize =
            userDefaults.object(forKey: Self.terminalFontSizeKey) is NSNumber
            ? TerminalStyle.clamped(userDefaults.double(forKey: Self.terminalFontSizeKey)) : TerminalStyle.defaultFontSize
        if let stored = userDefaults.string(forKey: Self.voiceLocaleKey), !stored.isEmpty {
            chosenVoiceLanguage = SpeechLanguage(localeIdentifier: stored)
        } else if let legacy = userDefaults.string(forKey: Self.legacyVoiceLanguageKey).flatMap(VoiceLanguageCatalog.language(forLegacyValue:)) {
            chosenVoiceLanguage = legacy
            userDefaults.set(legacy.localeIdentifier, forKey: Self.voiceLocaleKey)
        }
    }

    public func terminalStyle(systemIsDark: Bool) -> TerminalStyle {
        TerminalStyle(appearance: terminalAppearance, fontSize: terminalFontSize, systemIsDark: systemIsDark)
    }

    public func voiceLanguage(supported: [String], currentLocale: String) -> SpeechLanguage {
        chosenVoiceLanguage ?? VoiceLanguageCatalog.defaultLanguage(supported: supported, currentLocale: currentLocale)
    }

    public func chooseVoiceLanguage(_ language: SpeechLanguage) {
        chosenVoiceLanguage = language
        userDefaults.set(language.localeIdentifier, forKey: Self.voiceLocaleKey)
    }
}
