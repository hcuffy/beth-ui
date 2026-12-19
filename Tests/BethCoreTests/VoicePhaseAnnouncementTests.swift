import Testing

@testable import BethCore

struct VoicePhaseAnnouncementTests {
    @Test func phasesThatChangeWhatTheUserCanDoAreAnnounced() {
        #expect(VoicePhase.listening.spokenAnnouncement == "Listening")
        #expect(VoicePhase.finishing.spokenAnnouncement == "Finishing")
        #expect(VoicePhase.review("run tests").spokenAnnouncement == "You said: run tests")
        #expect(VoicePhase.notice("Nothing heard").spokenAnnouncement == "Nothing heard")
        #expect(VoicePhase.failed("No microphone was found.").spokenAnnouncement == "Error: No microphone was found.")
    }

    @Test func idleAndPreparingStaySilent() {
        #expect(VoicePhase.idle.spokenAnnouncement == nil)
        #expect(VoicePhase.preparing.spokenAnnouncement == nil)
    }

    @Test func announcementsAreSingleLine() {
        let announcement = VoicePhase.review("one\ntwo").spokenAnnouncement ?? ""
        #expect(!announcement.contains("\n"))
        #expect(announcement.hasPrefix("You said: one"))
    }

    @Test func blockedPhaseNamesWhatIsMissing() throws {
        let announcement = try #require(VoicePhase.needsModel(.english).spokenAnnouncement)
        #expect(announcement.contains("speech model"))
    }
}
