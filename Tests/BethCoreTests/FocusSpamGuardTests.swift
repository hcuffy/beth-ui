import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusSpamGuardTests {
    @Test func aBurstOfThreeMessagesGetsOneReply() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        fixture.incoming("1800000051.000100")
        fixture.incoming("1800000052.000100")
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.pendingEntries.map(\.incomingMessageTs) == ["1800000050.000100"])
        #expect(fixture.store.pendingEntries.first?.senderDisplayName == "Ann Example")
    }

    @Test func aSecondPersonGetsTheirOwnReply() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel(), FocusFixtures.channel("D000B", user: "U000B")] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        fixture.incoming("1800000055.000100", in: "D000B", from: "U000B")
        await fixture.store.poll()
        #expect(Set(fixture.client.posts.map(\.channelId)) == ["D000A", "D000B"])
        #expect(fixture.store.pendingEntries.count == 2)
    }

    @Test func afterHenryRepliesANewMessageGetsANewReply() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.client.add(FocusFixtures.own("1800000100.000100"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        #expect(fixture.client.posts.count == 1)
        fixture.incoming("1800000200.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.pendingEntries.map(\.incomingMessageTs) == ["1800000200.000100"])
    }

    @Test func focusOffSendsNothingAndReadsNothing() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.client.historyCalls == 0)
        #expect(fixture.store.status == .off)
    }

    @Test func messagesFromBeforeFocusStartedAreNeverAnswered() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.incoming("1799999000.000100")
        fixture.store.setEnabled(true)
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func groupMessagesBotsAndSlackbotGetNoReply() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure {
            $0.channels = [FocusFixtures.channel("G000C"), FocusFixtures.channel("D000S", user: "USLACKBOT"), FocusFixtures.channel("D000A")]
        }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100", in: "G000C")
        fixture.incoming("1800000050.000100", in: "D000S", from: "USLACKBOT")
        fixture.client.add(FocusFixtures.message("1800000050.000100", botId: "B000"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func theReplyUsesTheRunningTimerTemplate() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        await fixture.receive("Write report", startingAt: 3600)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let text = try #require(fixture.client.posts.first?.text)
        #expect(text.contains("Henry's currently focused right now. Working on Write report since 09:00, I will notify him."))
    }

    @Test func aStoppedTimerOrATimerProblemGetsTheGenericReply() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel(), FocusFixtures.channel("D000B", user: "U000B")] }
        fixture.store.setEnabled(true)
        await fixture.receive("Write report")
        await fixture.store.receive(.unavailable("TMetric is not linked"))
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        let text = try #require(fixture.client.posts.first?.text)
        #expect(!text.contains("working on"))
        #expect(fixture.store.status.line.contains("TMetric is not linked"))
        await fixture.store.receive(.stopped)
        fixture.incoming("1800000055.000100", in: "D000B", from: "U000B")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.client.posts.allSatisfy { !$0.text.contains("working on") })
    }
}
