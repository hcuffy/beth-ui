import Foundation

public enum VoicePermissionKind: String, CaseIterable, Sendable {
    case microphone
    case speechRecognition

    public var title: String {
        switch self {
        case .microphone: "Microphone"
        case .speechRecognition: "Speech recognition"
        }
    }

    public var settingsUrl: String {
        switch self {
        case .microphone: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        case .speechRecognition: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition"
        }
    }
}

public enum VoicePermissionStatus: Equatable, Sendable {
    case notDetermined
    case granted
    case denied
    case restricted
}

public struct VoicePermissions: Equatable, Sendable {
    public var microphone: VoicePermissionStatus
    public var speechRecognition: VoicePermissionStatus

    public init(microphone: VoicePermissionStatus, speechRecognition: VoicePermissionStatus) {
        self.microphone = microphone
        self.speechRecognition = speechRecognition
    }

    public func status(of kind: VoicePermissionKind) -> VoicePermissionStatus {
        switch kind {
        case .microphone: microphone
        case .speechRecognition: speechRecognition
        }
    }

    public var access: VoiceAccess {
        for kind in VoicePermissionKind.allCases {
            let status = status(of: kind)
            if status == .denied || status == .restricted { return .blocked(VoiceBlock(kind: kind, status: status)) }
        }
        return VoicePermissionKind.allCases.contains { status(of: $0) == .notDetermined } ? .needsPrompt : .ready
    }
}

public struct VoiceBlock: Equatable, Sendable {
    public var kind: VoicePermissionKind
    public var status: VoicePermissionStatus

    public init(kind: VoicePermissionKind, status: VoicePermissionStatus) {
        self.kind = kind
        self.status = status
    }

    public var canOpenSettings: Bool { status == .denied }

    public var message: String {
        if status == .restricted {
            return "\(kind.title) is restricted on this Mac, for example by a profile or parental controls. Beth cannot ask for it."
        }
        return "\(kind.title) access is off for Beth. Open System Settings → Privacy & Security → \(kind.title) and turn Beth on."
    }
}

public enum VoiceAccess: Equatable, Sendable {
    case ready
    case needsPrompt
    case blocked(VoiceBlock)
}
