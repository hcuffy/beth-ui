import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationMentionReplyTests {
    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.store.setEnabled(true)
        return fixture
    }

    @Test func aMentionGetsAThreadReply() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        await fixture.store.poll()
        #expect(
            fixture.client.posts == [
                SlackOutgoingMessage(
                    channelId: "C000A", text: "I'm currently on vacation and away from Slack.", threadTs: "1800000050.000100")
            ])
    }

    @Test func aMentionInsideAThreadRepliesToThatThread() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000090.000100", thread: "1800000050.000100")] }
        await fixture.store.poll()
        #expect(fixture.client.posts.map(\.threadTs) == ["1800000050.000100"])
    }

    @Test func theSameThreadIsAnsweredOnce() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure {
            $0.mentions = [
                VacationFixtures.mention("1800000050.000100"),
                VacationFixtures.mention("1800000090.000100", thread: "1800000050.000100"),
            ]
        }
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }

    @Test func aDifferentThreadOrChannelGetsItsOwnReply() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure {
            $0.mentions = [
                VacationFixtures.mention("1800000050.000100"),
                VacationFixtures.mention("1800000060.000100"),
                VacationFixtures.mention("1800000050.000100", in: "C000B"),
            ]
        }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 3)
        #expect(Set(fixture.client.posts.map { "\($0.channelId):\($0.threadTs ?? "")" }).count == 3)
    }

    @Test func mentionsFromBeforeTheStartAreIgnored() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1799999000.000100")] }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func selfBotSubtypeAndExternalMentionsAreIgnored() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        var bot = VacationFixtures.mention("1800000051.000100")
        bot.botId = "B000"
        var system = VacationFixtures.mention("1800000052.000100")
        system.subtype = "channel_join"
        var external = VacationFixtures.mention("1800000053.000100")
        external.isExternal = true
        fixture.client.configure {
            $0.mentions = [VacationFixtures.mention("1800000050.000100", from: FocusFixtures.ownUserId), bot, system, external]
        }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func aDirectMessageMentionIsLeftToTheDirectMessageScan() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        var direct = VacationFixtures.mention("1800000050.000100", in: "D000A")
        direct.isDirect = true
        fixture.client.configure { $0.mentions = [direct] }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func aMissingSearchScopeKeepsDirectRepliesWorking() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.client.configure { $0.mentionError = .missingScope(needed: "search:read") }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.map(\.channelId) == ["D000A"])
        #expect(fixture.store.status == .active(replies: 1))
        #expect(fixture.store.mentionsNote == VacationStore.mentionsScopeNote)
        await fixture.store.poll()
        #expect(fixture.client.mentionCalls == 1)
    }

    @Test func aKnownMissingSearchScopeSkipsMentionsWithASoftNote() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure {
            $0.channels = [FocusFixtures.channel()]
            $0.scopes = ["chat:write", "im:history"]
        }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.mentionCalls == 0)
        #expect(fixture.client.posts.map(\.channelId) == ["D000A"])
        #expect(fixture.store.status == .active(replies: 1))
        #expect(fixture.store.mentionsNote == "Direct messages are answered. Mentions need the Slack search:read scope.")
    }

    @Test func withSearchScopeMentionsAreAnsweredAndThereIsNoNote() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.scopes = ["chat:write", "search:read"] }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        await fixture.store.poll()
        #expect(fixture.client.mentionCalls == 1)
        #expect(fixture.client.posts.count == 1)
        #expect(fixture.store.mentionsNote == nil)
    }

    @Test func checkingAgainRetriesMentionsAfterTheScopeIsAdded() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.scopes = ["chat:write"] }
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        fixture.client.direct.configure { $0.scopes = ["chat:write", "search:read"] }
        fixture.store.retry()
        #expect(await eventually { fixture.client.posts.count == 1 })
        #expect(fixture.store.mentionsNote == nil)
    }
}
