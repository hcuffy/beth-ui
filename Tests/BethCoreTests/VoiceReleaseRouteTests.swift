import Testing

@testable import BethCore

struct VoiceReleaseRouteTests {
    @Test(arguments: VoiceReleaseAction.allCases)
    func focusedFieldTypesInBothModes(action: VoiceReleaseAction) {
        #expect(VoiceRelease.route("git status", hasTextTarget: true, action: action) == .type("git status"))
    }

    @Test func noTargetRunsCommands() {
        #expect(VoiceRelease.route("open inbox", hasTextTarget: false, action: .runCommands) == .runCommand("open inbox"))
    }

    @Test func noTargetDictateOnlyReviews() {
        #expect(VoiceRelease.route("open inbox", hasTextTarget: false, action: .dictateOnly) == .review)
    }

    @Test func lineBreaksAndEscapesAreRemoved() {
        #expect(VoiceRelease.route("ls\n-la\u{1B}[A", hasTextTarget: true, action: .runCommands) == .type("ls -la[A"))
    }

    @Test func emptyTextWithTargetDoesNotType() {
        #expect(VoiceRelease.route("  ", hasTextTarget: true, action: .dictateOnly) == .review)
    }
}
