import AVFoundation
import BethCore
import Speech

struct SystemVoicePermissions: VoicePermissionProviding {
    func current() async -> VoicePermissions {
        VoicePermissions(
            microphone: Self.map(AVCaptureDevice.authorizationStatus(for: .audio)),
            speechRecognition: Self.map(SFSpeechRecognizer.authorizationStatus()))
    }

    func request() async -> VoicePermissions {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
            }
        }
        return await current()
    }

    private static func map(_ status: AVAuthorizationStatus) -> VoicePermissionStatus {
        switch status {
        case .authorized: .granted
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    private static func map(_ status: SFSpeechRecognizerAuthorizationStatus) -> VoicePermissionStatus {
        switch status {
        case .authorized: .granted
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }
}
