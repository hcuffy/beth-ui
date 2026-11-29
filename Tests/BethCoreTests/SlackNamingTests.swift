import Testing

@testable import BethCore

struct SlackNamingTests {
    @Test func groupNamesAreSplitIntoMembers() {
        #expect(SlackNaming.groupMembers(fromName: "mpdm-ann--bo--me-1") == "ann, bo, me")
        #expect(SlackNaming.groupMembers(fromName: "") == "Group message")
    }

    @Test func initialsUseTheFirstTwoWords() {
        #expect(SlackNaming.initials("Ann Example") == "AE")
        #expect(SlackNaming.initials("ann, bo, me") == "AB")
        #expect(SlackNaming.initials("") == "?")
    }

    @Test func channelLabels() {
        #expect(SlackNaming.channelLabel(name: "general", isDirect: false, isGroup: false) == "#general")
        #expect(SlackNaming.channelLabel(name: "U000", isDirect: true, isGroup: false) == "Direct message")
        #expect(SlackNaming.channelLabel(name: nil, isDirect: false, isGroup: true) == "Group message")
    }
}
