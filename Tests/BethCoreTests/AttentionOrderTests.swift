import Foundation
import Testing

@testable import BethCore

struct AttentionOrderTests {
    private typealias Fixtures = InboxFixtures

    @Test func permissionBeatsWaiting() {
        let permission = Fixtures.agent(id: SessionFixtures.firstId, status: .needsPermission, modified: Fixtures.base)
        let waiting = Fixtures.agent(id: SessionFixtures.secondId, status: .waitingForReply, modified: Fixtures.base.addingTimeInterval(60))
        #expect(AttentionOrder.mostUrgent([waiting, permission])?.id == permission.id)
    }

    @Test func newestWaitingWins() {
        let older = Fixtures.agent(id: SessionFixtures.firstId, status: .waitingForReply, modified: Fixtures.base)
        let newer = Fixtures.agent(id: SessionFixtures.secondId, status: .waitingForReply, modified: Fixtures.base.addingTimeInterval(60))
        #expect(AttentionOrder.mostUrgent([older, newer])?.id == newer.id)
    }

    @Test func workingIsIgnored() {
        #expect(AttentionOrder.mostUrgent([Fixtures.agent(status: .working)]) == nil)
    }
}
