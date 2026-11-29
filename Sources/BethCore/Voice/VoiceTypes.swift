import Foundation

public enum VoiceCaptureEvent: Equatable, Sendable {
    case level(Double)
    case transcript(String, isFinal: Bool)
}

public enum VoiceError: Error, Equatable, Sendable {
    case modelNotInstalled(VoiceLanguage)
    case languageUnsupported(VoiceLanguage)
    case onDeviceUnavailable(VoiceLanguage)
    case noMicrophone
    case failed(String)

    public var message: String {
        switch self {
        case .modelNotInstalled(let language): "The \(language.title) speech model is not installed on this Mac yet."
        case .languageUnsupported(let language): "\(language.title) is not supported for on-device speech recognition on this Mac."
        case .onDeviceUnavailable(let language):
            "On-device speech recognition for \(language.title) is not available. Beth never sends your voice to a server."
        case .noMicrophone: "No microphone was found."
        case .failed(let text): text
        }
    }
}

public protocol VoicePermissionProviding: Sendable {
    func current() async -> VoicePermissions
    func request() async -> VoicePermissions
}

public protocol SpeechCapturing: Sendable {
    func start(language: VoiceLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent>
    func stop() async
    func installModel(for language: VoiceLanguage) async throws(VoiceError)
}

public enum VoicePhase: Equatable, Sendable {
    case idle
    case requestingPermission
    case blocked(VoiceBlock)
    case needsModel(VoiceLanguage)
    case installingModel(VoiceLanguage)
    case preparing
    case listening
    case finishing
    case review(String)
    case notice(String)
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .requestingPermission, .installingModel, .preparing, .listening, .finishing: true
        case .idle, .blocked, .needsModel, .review, .notice, .failed: false
        }
    }

    public var isCapturing: Bool { self == .preparing || self == .listening }
}
