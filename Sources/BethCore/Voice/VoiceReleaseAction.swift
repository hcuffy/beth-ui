import Foundation

public enum VoiceReleaseAction: String, CaseIterable, Identifiable, Sendable {
    case runCommands
    case dictateOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .runCommands: "Run commands"
        case .dictateOnly: "Dictate only"
        }
    }
}
