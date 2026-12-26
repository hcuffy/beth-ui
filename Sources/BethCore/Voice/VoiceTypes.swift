import Foundation

public struct VoiceAudioRange: Equatable, Sendable {
    public let start: Duration
    public let end: Duration

    public init(start: Duration, end: Duration) {
        self.start = start
        self.end = end
    }
}

public enum VoiceCaptureEvent: Equatable, Sendable {
    case level(Double)
    case transcript(String, isFinal: Bool, audio: VoiceAudioRange? = nil)
    case position(Duration)
    case ended(VoiceError)
}

extension VoiceCaptureEvent {
    func shifted(by offset: Duration) -> VoiceCaptureEvent {
        guard case .transcript(let text, let isFinal, let audio?) = self else { return self }
        return .transcript(text, isFinal: isFinal, audio: VoiceAudioRange(start: offset + audio.start, end: offset + audio.end))
    }
}

public enum VoiceError: Error, Equatable, Sendable {
    case modelNotInstalled(SpeechLanguage)
    case languageUnsupported(SpeechLanguage)
    case onDeviceUnavailable(SpeechLanguage)
    case noMicrophone
    case failed(String)
    case notAllowed(String)

    public static let microphoneStopped = VoiceError.failed("The microphone stopped. Try again.")

    public var message: String {
        switch self {
        case .modelNotInstalled(let language): "The \(language.title) speech model is not installed on this Mac yet."
        case .languageUnsupported(let language): "\(language.title) is not supported for on-device speech recognition on this Mac."
        case .onDeviceUnavailable(let language):
            "On-device speech recognition for \(language.title) is not available. Beth never sends your voice to a server."
        case .noMicrophone: "No microphone was found."
        case .failed(let text), .notAllowed(let text): text
        }
    }

    public var isFault: Bool {
        switch self {
        case .failed, .noMicrophone: true
        case .modelNotInstalled, .languageUnsupported, .onDeviceUnavailable, .notAllowed: false
        }
    }
}

extension VoiceError: ClassifiedError {
    public var failureKind: FailureKind { .transient }
}

public protocol VoicePermissionProviding: Sendable {
    func current() async -> VoicePermissions
    func request() async -> VoicePermissions
}

public protocol SpeechCapturing: Sendable {
    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent>
    func stop() async
    func installModel(for language: SpeechLanguage) async throws(VoiceError)
}

public protocol ContinuousSpeechCapturing: SpeechCapturing {
    func start(language: SpeechLanguage, contextualStrings: [String]) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent>
    func finalize() async
}

public enum VoiceSuspension: Equatable, Sendable {
    case pushToTalk
    case speaking
}

public enum VoiceControlState: Equatable, Sendable {
    case off
    case starting
    case listening
    case hearing
    case deciding
    case confirming
    case suspended(VoiceSuspension)
    case failed(VoiceError)

    public var isCapturing: Bool {
        switch self {
        case .listening, .hearing, .deciding, .confirming: true
        case .off, .starting, .suspended, .failed: false
        }
    }
}

public struct VoiceUtterance: Equatable, Sendable {
    public let number: Int
    public let text: String
}

public enum VoicePhase: Equatable, Sendable {
    case idle
    case requestingPermission
    case blocked(VoiceBlock)
    case needsModel(SpeechLanguage)
    case installingModel(SpeechLanguage)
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

extension VoicePermissions {
    var listeningError: VoiceError? {
        switch access {
        case .ready: nil
        case .blocked(let block): .notAllowed(block.message)
        case .needsPrompt: .notAllowed("Voice needs microphone and speech recognition access before it can listen.")
        }
    }
}
