import Foundation
import Testing

@testable import BethCore

struct PushToTalkTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(_ tracker: inout PushToTalkTracker, down: Bool, after seconds: TimeInterval, key: PushToTalkKey = .rightOption)
        -> PushToTalkSignal?
    {
        tracker.handle(keyCode: key.keyCode, rawFlags: down ? key.deviceMask : 0, at: base.addingTimeInterval(seconds))
    }

    @Test func holdingBeginsAndReleasingEnds() {
        var tracker = PushToTalkTracker(key: .rightOption)
        #expect(event(&tracker, down: true, after: 0) == .began)
        #expect(tracker.isHeld)
        #expect(event(&tracker, down: false, after: 1.2) == .ended)
        #expect(!tracker.isHeld)
    }

    @Test func aQuickTapIsNotAnUtterance() {
        var tracker = PushToTalkTracker(key: .rightOption)
        #expect(event(&tracker, down: true, after: 0) == .began)
        #expect(event(&tracker, down: false, after: 0.1) == .tapped)
    }

    @Test func repeatedFlagEventsDoNotRestart() {
        var tracker = PushToTalkTracker(key: .rightOption)
        #expect(event(&tracker, down: true, after: 0) == .began)
        #expect(event(&tracker, down: true, after: 0.2) == nil)
        #expect(event(&tracker, down: false, after: 0.5) == .ended)
    }

    @Test func otherKeysAndTheLeftSideAreIgnored() {
        var tracker = PushToTalkTracker(key: .rightOption)
        #expect(tracker.handle(keyCode: 58, rawFlags: 0x20, at: base) == nil)
        #expect(tracker.handle(keyCode: PushToTalkKey.rightCommand.keyCode, rawFlags: PushToTalkKey.rightCommand.deviceMask, at: base) == nil)
        #expect(!tracker.isHeld)
    }

    @Test func releasingWithoutAPressDoesNothing() {
        var tracker = PushToTalkTracker(key: .rightOption)
        #expect(event(&tracker, down: false, after: 1) == nil)
    }

    @Test func everyKeyHasItsOwnCodeAndMask() {
        #expect(Set(PushToTalkKey.allCases.map(\.keyCode)).count == PushToTalkKey.allCases.count)
        #expect(Set(PushToTalkKey.allCases.map(\.deviceMask)).count == PushToTalkKey.allCases.count)
        var tracker = PushToTalkTracker(key: .rightShift)
        #expect(event(&tracker, down: true, after: 0, key: .rightShift) == .began)
    }

    @Test func resetClearsAHeldKey() {
        var tracker = PushToTalkTracker(key: .rightOption)
        _ = event(&tracker, down: true, after: 0)
        tracker.reset()
        #expect(!tracker.isHeld)
    }
}
