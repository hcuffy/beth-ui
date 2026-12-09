import Foundation

public struct SpeechLanguage: Hashable, Identifiable, Sendable {
    public static let english = SpeechLanguage(localeIdentifier: "en-US")
    public static let german = SpeechLanguage(localeIdentifier: "de-DE")

    public let localeIdentifier: String

    public var id: String { localeIdentifier }

    public var title: String { title(in: .current) }

    public init(localeIdentifier: String) {
        let base = localeIdentifier.split(separator: "@", maxSplits: 1).first.map(String.init) ?? localeIdentifier
        self.localeIdentifier = base.replacingOccurrences(of: "_", with: "-")
    }

    public init(legacy: VoiceLanguage) {
        self.init(localeIdentifier: legacy.localeIdentifier)
    }

    public func title(in displayLocale: Locale) -> String {
        displayLocale.localizedString(forIdentifier: localeIdentifier) ?? localeIdentifier
    }

    public var languageCode: String {
        localeIdentifier.split(separator: "-").first.map { $0.lowercased() } ?? localeIdentifier.lowercased()
    }

    public static func == (lhs: SpeechLanguage, rhs: SpeechLanguage) -> Bool {
        lhs.localeIdentifier.lowercased() == rhs.localeIdentifier.lowercased()
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(localeIdentifier.lowercased())
    }
}
