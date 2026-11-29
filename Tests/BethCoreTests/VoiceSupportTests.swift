import Foundation
import Testing

@testable import BethCore

struct VoiceSupportTests {
    @Test func silenceIsZeroAndFullScaleIsOne() {
        #expect(AudioLevel.normalized(rms: 0) == 0)
        #expect(AudioLevel.normalized(rms: 0.001) == 0)
        #expect(AudioLevel.normalized(rms: 1) == 1)
        #expect(AudioLevel.normalized(rms: 5) == 1)
    }

    @Test func louderIsHigher() {
        #expect(AudioLevel.normalized(rms: 0.05) > AudioLevel.normalized(rms: 0.01))
        #expect(AudioLevel.normalized(rms: 0.01) > 0)
    }

    @Test func rmsOfASquareWave() {
        let samples: [Float] = [0.5, -0.5, 0.5, -0.5]
        #expect(samples.withUnsafeBufferPointer { AudioLevel.rms(of: $0) } == 0.5)
        #expect([Float]().withUnsafeBufferPointer { AudioLevel.rms(of: $0) } == 0)
    }

    @Test func accessMapping() {
        #expect(VoicePermissions(microphone: .granted, speechRecognition: .granted).access == .ready)
        #expect(VoicePermissions(microphone: .notDetermined, speechRecognition: .granted).access == .needsPrompt)
        #expect(VoicePermissions(microphone: .granted, speechRecognition: .notDetermined).access == .needsPrompt)
        #expect(
            VoicePermissions(microphone: .notDetermined, speechRecognition: .denied).access
                == .blocked(VoiceBlock(kind: .speechRecognition, status: .denied)))
    }

    @Test func settingsLinksPointToThePrivacyPanes() {
        #expect(VoicePermissionKind.microphone.settingsUrl.hasSuffix("Privacy_Microphone"))
        #expect(VoicePermissionKind.speechRecognition.settingsUrl.hasSuffix("Privacy_SpeechRecognition"))
    }

    @Test func installedLocalesMatchWhateverSeparatorTheSystemUses() {
        #expect(VoiceLocale.isInstalled("en-US", in: ["en_GB", "en_US"]))
        #expect(VoiceLocale.isInstalled("en_US", in: ["en-us"]))
        #expect(!VoiceLocale.isInstalled("de-DE", in: ["en_GB", "en_US"]))
        #expect(!VoiceLocale.isInstalled("en-US", in: []))
    }

    @Test func languagesUseOnDeviceLocales() {
        #expect(VoiceLanguage.english.localeIdentifier == "en-US")
        #expect(VoiceLanguage.german.localeIdentifier == "de-DE")
    }

    @MainActor @Test func voiceIsOffByDefaultAndSettingsPersist() throws {
        let defaults = try #require(UserDefaults(suiteName: "voice-settings-\(UUID().uuidString)"))
        let settings = AppSettings(userDefaults: defaults)
        #expect(!settings.voiceEnabled)
        #expect(settings.voiceLanguage == .english)
        #expect(settings.pushToTalkKey == .rightOption)
        settings.voiceEnabled = true
        settings.voiceLanguage = .german
        settings.pushToTalkKey = .rightControl
        let reloaded = AppSettings(userDefaults: defaults)
        #expect(reloaded.voiceEnabled)
        #expect(reloaded.voiceLanguage == .german)
        #expect(reloaded.pushToTalkKey == .rightControl)
    }
}
