import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationDirectReplyTests {
    private let defaultText = "I'm currently on vacation and away from Slack."

    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        return fixture
    }

    @Test func aDirectMessageGetsTheAwayReply() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts == [SlackOutgoingMessage(channelId: "D000A", text: defaultText)])
        #expect(fixture.store.status == .active(replies: 1))
    }

    @Test func theReplyUsesTheCustomMessageAndTheReturnDate() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.settings.vacation.message = "Out of office"
        fixture.store.setReturnDateEnabled(true)
        fixture.settings.vacation.returnDay = VacationFixtures.returnDay(10)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.map(\.text) == ["Out of office. I'll be back on Monday, 25 January 2027."])
        #expect(fixture.store.replyPreview == "Out of office. I'll be back on Monday, 25 January 2027.")
        #expect(fixture.store.returnDateText == "Monday, 25 January 2027")
    }

    @Test func offSendsNothingAndReadsNothing() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.client.direct.historyCalls == 0)
        #expect(fixture.client.mentionCalls == 0)
        #expect(fixture.store.status == .off)
    }

    @Test func messagesFromBeforeVacationStartedAreNeverAnswered() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.incoming("1799999000.000100")
        fixture.store.setEnabled(true)
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func groupMessagesBotsSubtypesAndSlackbotGetNoReply() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure {
            $0.channels = [FocusFixtures.channel("G000C"), FocusFixtures.channel("D000S", user: "USLACKBOT"), FocusFixtures.channel("D000A")]
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100", in: "G000C")
        fixture.incoming("1800000050.000100", in: "D000S", from: "USLACKBOT")
        fixture.client.direct.add(FocusFixtures.message("1800000050.000100", botId: "B000"), to: "D000A")
        fixture.client.direct.add(FocusFixtures.message("1800000051.000100", subtype: "channel_join"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func slackConnectChatsGetNoReply() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        var channel = FocusFixtures.channel()
        channel.isExtShared = true
        fixture.client.direct.configure { $0.channels = [channel] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func ifYouAnsweredYourselfNothingIsSent() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        fixture.client.direct.add(FocusFixtures.own("1800000060.000100"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func aSecondPersonGetsTheirOwnReply() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel(), FocusFixtures.channel("D000B", user: "U000B")] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        fixture.incoming("1800000055.000100", in: "D000B", from: "U000B")
        await fixture.store.poll()
        #expect(Set(fixture.client.posts.map(\.channelId)) == ["D000A", "D000B"])
    }
}
