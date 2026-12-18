import Foundation
import Testing

@testable import BethCore

struct FocusReplyCheckTests {
    private let entry = FocusFixtures.entry(incoming: "1800000050.000100", autoReply: "1800000060.000100")

    private func replied(_ messages: [SlackDirectMessage]) -> Bool {
        FocusReplyCheck.hasReplied(entry, in: messages, ownUserId: FocusFixtures.ownUserId)
    }

    @Test func henrysReplyAfterTheIncomingMessageClearsTheEntry() {
        #expect(replied([FocusFixtures.own("1800000100.000100")]))
    }

    @Test func theAutoReplyAloneDoesNotClearTheEntry() {
        #expect(!replied([FocusFixtures.own("1800000060.000100")]))
    }

    @Test func henrysMessageBeforeTheIncomingMessageDoesNotClearTheEntry() {
        #expect(!replied([FocusFixtures.own("1800000040.000100")]))
    }

    @Test func theOtherPersonsLaterMessageDoesNotClearTheEntry() {
        #expect(!replied([FocusFixtures.message("1800000200.000100"), FocusFixtures.message("1800000060.000100", from: "U000B")]))
    }

    @Test func noMessagesMeansNoReply() {
        #expect(!replied([]))
    }
}
