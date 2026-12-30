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

    @Test func releaseFreesTheLockWhileADuplicateOfItsDescriptorIsStillOpen() throws {
        let directory = NSTemporaryDirectory() + "beth-lock-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let first = InstanceLock(path: directory + "/instance.lock")
        #expect(first.acquire() == .acquired)
        let descriptor = try #require(openDescriptor(of: directory + "/instance.lock"))
        let duplicate = dup(descriptor)
        defer { close(duplicate) }
        try #require(duplicate >= 0)
        first.release()
        let second = InstanceLock(path: directory + "/instance.lock")
        #expect(second.acquire() == .acquired)
    }

    private func openDescriptor(of path: String) -> Int32? {
        var expected = stat()
        guard stat(path, &expected) == 0 else { return nil }
        return (0..<getdtablesize()).first { descriptor in
            var found = stat()
            return fstat(descriptor, &found) == 0 && found.st_dev == expected.st_dev && found.st_ino == expected.st_ino
        }
    }
}
