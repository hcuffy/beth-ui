import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusPollingEfficiencyTests {
    private func enabled() async throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make(storing: false)
        fixture.store.setEnabled(true)
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        return fixture
    }

    @Test func channelWhoseUpdatedTimeDidNotAdvanceIsNotFetchedAgain() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        await fixture.store.poll()
        let afterFirst = fixture.client.historyCalls
        #expect(afterFirst == 1)
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.historyCalls == afterFirst)
    }

    @Test func channelWithNewActivityIsFetchedFromTheLastSeenMessage() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.count == 1)
        fixture.client.add(FocusFixtures.own("1800000300.000100"), to: "D000A")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        let last = try #require(fixture.client.sinceRequests(for: "D000A").last.flatMap(Double.init))
        #expect(abs(last - 1_800_000_100.0001) < 0.001)
    }

    @Test func firstFetchStartsAtTheFocusStartTime() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        await fixture.store.poll()
        let first = try #require(fixture.client.sinceRequests(for: "D000A").first.flatMap(Double.init))
        #expect(first == FocusFixtures.started.timeIntervalSince1970)
    }

    @Test func failedSendKeepsTheChannelDueForTheNextPoll() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.postError = .transport(message: "offline") }
        fixture.incoming("1800000100.000100")
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.isEmpty)
        fixture.client.configure { $0.postError = nil }
        fixture.store.channelBackoff.removeAll()
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.count == 1)
    }

    @Test func staleScanIsRepeatedEvenWithoutNewActivity() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        await fixture.store.poll()
        let scan = try #require(fixture.store.channelScans["D000A"])
        let later = scan.scannedAt.addingTimeInterval(FocusChannelScan.rescanInterval + 1)
        #expect(!scan.isFresh(for: FocusFixtures.channel(), now: later))
        #expect(scan.isFresh(for: FocusFixtures.channel(), now: scan.scannedAt.addingTimeInterval(5)))
    }

    @Test func pendingEntriesAreCapped() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        let total = FocusStore.maximumPendingEntries + 10
        var channels: [SlackDirectChannel] = []
        for number in 0..<total {
            let id = "D\(String(format: "%05d", number))"
            channels.append(FocusFixtures.channel(id, user: "U\(String(format: "%05d", number))"))
            fixture.incoming("1800000100.\(String(format: "%06d", number))", in: id, from: "U\(String(format: "%05d", number))")
        }
        fixture.client.configure { $0.channels = channels }
        await fixture.store.poll()
        #expect(fixture.store.pendingEntries.count == FocusStore.maximumPendingEntries)
    }

    @Test func rateLimitedPollMakesNoSlackReads() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.readError = .rateLimited(retryAfterSeconds: 120) }
        await fixture.store.poll()
        let calls = fixture.client.directChannelCalls
        #expect(fixture.store.rateLimitedUntil != nil)
        fixture.client.configure { $0.readError = nil }
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.directChannelCalls == calls)
        #expect(fixture.client.historyCalls == 0)
        guard case .problem(.message(let message)) = fixture.store.status else {
            Issue.record("expected a rate limit problem")
            return
        }
        #expect(message.contains("rate limited"))
    }

    @Test func pendingReplyChecksStopOnceRateLimited() async throws {
        let fixture = try await enabled()
        defer { fixture.cleanUp() }
        fixture.store.pendingEntries = [
            FocusFixtures.entry(channel: "D000A"), FocusFixtures.entry(channel: "D000B"), FocusFixtures.entry(channel: "D000C"),
        ]
        fixture.client.configure { $0.readError = .rateLimited(retryAfterSeconds: 60) }
        await fixture.store.removeAnswered(using: fixture.client, ownUserId: FocusFixtures.ownUserId)
        #expect(fixture.client.historyCalls == 1)
        #expect(fixture.store.isRateLimited)
    }
}
