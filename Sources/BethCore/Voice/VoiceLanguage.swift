import Foundation

public enum VoiceLanguage: String, CaseIterable, Identifiable, Sendable {
    case english
    case german

    public var id: String { rawValue }

    public var localeIdentifier: String {
        switch self {
        case .english: "en-US"
        case .german: "de-DE"
        }
    }

    public var title: String {
        switch self {
        case .english: "English"
        case .german: "Deutsch"
        }
    }
}
