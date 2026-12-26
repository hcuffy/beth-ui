import Foundation
import Testing

@testable import BethCore

struct InstanceLockTests {
    @Test func onlyOneHolderAtATimeAndReleaseHandsItOver() {
        let directory = NSTemporaryDirectory() + "beth-lock-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let first = InstanceLock(path: directory + "/instance.lock")
        let second = InstanceLock(path: directory + "/instance.lock")
        #expect(first.acquire() == .acquired)
        #expect(first.acquire() == .acquired)
        #expect(second.acquire() == .heldElsewhere)
        first.release()
        #expect(second.acquire() == .acquired)
    }

    @Test func anUnusablePathIsNotReportedAsAnotherCopy() {
        #expect(InstanceLock(path: "/dev/null/instance.lock").acquire() == .unavailable)
    }
}
