import Foundation
import Testing

@testable import BethCore

struct VacationMentionFilterTests {
    private let started = FocusFixtures.started
    private let own = FocusFixtures.ownUserId

    private func eligible(_ mention: SlackMentionMessage) -> Bool {
        VacationMentionFilter.isEligible(mention, ownUserId: own, startedAt: started)
    }

    @Test func aPersonMentioningYouAfterTheStartQualifies() {
        #expect(eligible(VacationFixtures.mention("1800000050.000100")))
    }

    @Test func aMentionWithADisplayNameSuffixQualifies() {
        #expect(eligible(VacationFixtures.mention("1800000050.000100", text: "Hi <@U000ME|alex>")))
    }

    @Test func mentionsBeforeTheStartDoNotQualify() {
        #expect(!eligible(VacationFixtures.mention("1799999000.000100")))
    }

    @Test func yourOwnMessagesSlackbotAndMissingUsersDoNotQualify() {
        #expect(!eligible(VacationFixtures.mention("1800000050.000100", from: own)))
        #expect(!eligible(VacationFixtures.mention("1800000050.000100", from: "USLACKBOT")))
        #expect(!eligible(VacationFixtures.mention("1800000050.000100", from: nil)))
    }

    @Test func botsAppsAndSystemMessagesDoNotQualify() {
        var bot = VacationFixtures.mention("1800000050.000100")
        bot.botId = "B000"
        var app = VacationFixtures.mention("1800000050.000100")
        app.appId = "A000"
        var system = VacationFixtures.mention("1800000050.000100")
        system.subtype = "channel_join"
        #expect(!eligible(bot))
        #expect(!eligible(app))
        #expect(!eligible(system))
    }

    @Test func directMessagesAndSlackConnectChannelsDoNotQualify() {
        var direct = VacationFixtures.mention("1800000050.000100")
        direct.isDirect = true
        var external = VacationFixtures.mention("1800000050.000100")
        external.isExternal = true
        #expect(!eligible(direct))
        #expect(!eligible(external))
        #expect(!eligible(VacationFixtures.mention("1800000050.000100", in: "D000A")))
    }

    @Test func aMessageThatDoesNotMentionYouDoesNotQualify() {
        #expect(!eligible(VacationFixtures.mention("1800000050.000100", text: "Hi <@U000OTHER>")))
    }

    @Test func theThreadRootIsTheThreadOrTheMessageItself() {
        #expect(VacationFixtures.mention("1800000050.000100").threadRoot == "1800000050.000100")
        #expect(VacationFixtures.mention("1800000050.000100", thread: "1800000040.000100").threadRoot == "1800000040.000100")
    }
}
