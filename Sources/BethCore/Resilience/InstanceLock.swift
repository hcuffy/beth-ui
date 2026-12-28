import Foundation
import Synchronization

public final class InstanceLock: Sendable {
    public enum Outcome: Equatable, Sendable {
        case acquired
        case heldElsewhere
        case unavailable
    }

    public static let shared = InstanceLock(path: BethSupportPaths().instanceLock)

    private let path: String
    private let descriptor = Mutex<Int32?>(nil)

    public init(path: String) {
        self.path = path
    }

    public func acquire() -> Outcome {
        descriptor.withLock { held in
            guard held == nil else { return .acquired }
            let directory = (path as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(
                atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let opened = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
            guard opened >= 0 else { return .unavailable }
            guard flock(opened, LOCK_EX | LOCK_NB) == 0 else {
                let isContended = errno == EWOULDBLOCK
                close(opened)
                return isContended ? .heldElsewhere : .unavailable
            }
            held = opened
            return .acquired
        }
    }

    public func release() {
        descriptor.withLock { held in
            if let held {
                flock(held, LOCK_UN)
                close(held)
            }
            held = nil
        }
    }

    deinit {
        release()
    }
}
