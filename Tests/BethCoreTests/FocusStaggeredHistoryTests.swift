import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusStaggeredHistoryTests {
    @Test func everyChannelIsAnsweredWhenHistoriesArriveAtDifferentTimes() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let ids = (10..<22).map { "D000\($0)" }
        fixture.client.configure { state in
            state.channels = ids.map { FocusFixtures.channel($0) }
            state.historyDelays = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, .milliseconds(15 * ($0 + 1))) })
        }
        fixture.store.setEnabled(true)
        for id in ids { fixture.incoming("1800000050.000100", in: id) }
        await fixture.store.poll()
        #expect(fixture.client.posts.count == ids.count)
        #expect(Set(fixture.client.posts.map(\.channelId)) == Set(ids))
    }
}
