import Foundation
import Testing

@testable import BethCore

struct AttentionTransitionDetectorTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func snapshot(_ status: AgentStatus, id: String = SessionFixtures.firstId) -> SessionSnapshot {
        SessionSnapshot(session: SessionFixtures.session(id: id), status: status, isLive: true, paneId: nil)
    }

    @Test func firstLoadNeverNotifies() {
        var detector = AttentionTransitionDetector()
        #expect(detector.detect([snapshot(.needsPermission)], now: start).isEmpty)
        #expect(detector.detect([snapshot(.needsPermission)], now: start.addingTimeInterval(1)).isEmpty)
    }

    @Test func notifiesOnEnteringAttentionOnly() {
        var detector = AttentionTransitionDetector()
        _ = detector.detect([snapshot(.working)], now: start)
        let events = detector.detect([snapshot(.waitingForReply)], now: start.addingTimeInterval(5))
        #expect(events.map(\.status) == [.waitingForReply])
        #expect(detector.detect([snapshot(.needsPermission)], now: start.addingTimeInterval(10)).isEmpty)
        #expect(detector.detect([snapshot(.idle)], now: start.addingTimeInterval(11)).isEmpty)
    }

    @Test func cooldownSuppressesFlapping() {
        var detector = AttentionTransitionDetector()
        _ = detector.detect([snapshot(.working)], now: start)
        #expect(detector.detect([snapshot(.waitingForReply)], now: start.addingTimeInterval(1)).count == 1)
        _ = detector.detect([snapshot(.working)], now: start.addingTimeInterval(2))
        #expect(detector.detect([snapshot(.waitingForReply)], now: start.addingTimeInterval(3)).isEmpty)
        _ = detector.detect([snapshot(.working)], now: start.addingTimeInterval(40))
        #expect(detector.detect([snapshot(.waitingForReply)], now: start.addingTimeInterval(41)).count == 1)
    }

    @Test func newSessionAfterFirstLoadCanNotify() {
        var detector = AttentionTransitionDetector()
        _ = detector.detect([], now: start)
        #expect(detector.detect([snapshot(.needsPermission)], now: start.addingTimeInterval(1)).count == 1)
    }
}
