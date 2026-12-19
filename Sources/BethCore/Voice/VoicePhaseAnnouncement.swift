import Foundation

extension VoicePhase {
    public var spokenAnnouncement: String? {
        switch self {
        case .idle, .preparing: nil
        case .requestingPermission: "Waiting for permission"
        case .blocked(let block): "\(block.kind.title) is not available. \(block.message)"
        case .needsModel(let language): VoiceError.modelNotInstalled(language).message
        case .installingModel(let language): "Installing the \(language.title) speech model"
        case .listening: "Listening"
        case .finishing: "Finishing"
        case .review(let text): "You said: \(ControlCharacterSanitizer.singleLine(text))"
        case .notice(let text): ControlCharacterSanitizer.singleLine(text)
        case .failed(let text): "Error: \(ControlCharacterSanitizer.singleLine(text))"
        }
    }
}
