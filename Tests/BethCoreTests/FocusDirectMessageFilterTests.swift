import Foundation
import Testing

@testable import BethCore

struct FocusDirectMessageFilterTests {
    private let incoming = "1800000050.000100"

    private func trigger(
        _ messages: [SlackDirectMessage], channel: SlackDirectChannel = FocusFixtures.channel()
    ) -> SlackDirectMessage? {
        FocusDirectMessageFilter.triggeringMessage(
            FocusScanInput(channel: channel, messages: messages, ownUserId: FocusFixtures.ownUserId, focusStartedAt: FocusFixtures.started))
    }

    @Test func acceptsAPersonalOneToOneMessage() {
        #expect(trigger([FocusFixtures.message(incoming)])?.ts == incoming)
    }

    @Test func rejectsGroupAndOtherNonDirectChannels() {
        #expect(trigger([FocusFixtures.message(incoming)], channel: FocusFixtures.channel("G000C")) == nil)
        #expect(trigger([FocusFixtures.message(incoming)], channel: FocusFixtures.channel("C000C")) == nil)
        #expect(trigger([FocusFixtures.message(incoming)], channel: FocusFixtures.channel("D000A", user: nil)) == nil)
    }

    @Test func rejectsOwnMessagesAndTheAutoReply() {
        #expect(trigger([FocusFixtures.own(incoming)]) == nil)
        #expect(trigger([FocusFixtures.message(incoming, from: FocusFixtures.ownUserId)]) == nil)
    }

    @Test func rejectsBotAppAndSubtypeMessages() {
        #expect(trigger([FocusFixtures.message(incoming, botId: "B000")]) == nil)
        #expect(trigger([FocusFixtures.message(incoming, appId: "A000")]) == nil)
        #expect(trigger([FocusFixtures.message(incoming, subtype: "bot_message")]) == nil)
        #expect(trigger([FocusFixtures.message(incoming, subtype: "channel_join")]) == nil)
        #expect(trigger([FocusFixtures.message(incoming, from: nil)]) == nil)
    }

    @Test func rejectsSlackbotAndSelfDirectMessages() {
        let slackbot = FocusFixtures.channel("D000S", user: FocusDirectMessageFilter.slackbotUserId)
        #expect(trigger([FocusFixtures.message(incoming, from: "USLACKBOT")], channel: slackbot) == nil)
        let selfChannel = FocusFixtures.channel("D000M", user: FocusFixtures.ownUserId)
        #expect(trigger([FocusFixtures.message(incoming, from: "U000A")], channel: selfChannel) == nil)
    }

    @Test func rejectsSlackConnectExternalDirectMessages() {
        var external = FocusFixtures.channel()
        external.isExtShared = true
        #expect(!FocusDirectMessageFilter.isEligible(external, ownUserId: FocusFixtures.ownUserId))
        #expect(trigger([FocusFixtures.message(incoming)], channel: external) == nil)
    }

    @Test func acceptsInternalDirectMessagesWhenTheFlagIsFalseOrOmitted() {
        var workspaceChannel = FocusFixtures.channel()
        workspaceChannel.isExtShared = false
        #expect(FocusDirectMessageFilter.isEligible(workspaceChannel, ownUserId: FocusFixtures.ownUserId))
        #expect(FocusDirectMessageFilter.isEligible(FocusFixtures.channel(), ownUserId: FocusFixtures.ownUserId))
        #expect(trigger([FocusFixtures.message(incoming)], channel: workspaceChannel)?.ts == incoming)
    }

    @Test func rejectsMessagesAtOrBeforeFocusStart() {
        #expect(trigger([FocusFixtures.message("1800000000.000000")]) == nil)
        #expect(trigger([FocusFixtures.message("1799999999.000100")]) == nil)
        #expect(trigger([FocusFixtures.message("1800000000.000001")]) != nil)
    }

    @Test func rejectsMessagesFromSomeoneElseInTheChannel() {
        #expect(trigger([FocusFixtures.message(incoming, from: "U000B")]) == nil)
    }

    @Test func aBurstTriggersOnTheFirstMessage() {
        let burst = [
            FocusFixtures.message("1800000070.000100"), FocusFixtures.message("1800000050.000100"), FocusFixtures.message("1800000060.000100"),
        ]
        #expect(trigger(burst)?.ts == "1800000050.000100")
    }

    @Test func messagesBeforeOwnLastMessageAreAnswered() {
        let messages = [FocusFixtures.message("1800000050.000100"), FocusFixtures.own("1800000060.000100")]
        #expect(trigger(messages) == nil)
        let later = messages + [FocusFixtures.message("1800000070.000100")]
        #expect(trigger(later)?.ts == "1800000070.000100")
    }
}
