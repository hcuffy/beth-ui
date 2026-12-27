import Foundation
import Synchronization

final class McpChildProcesses: Sendable {
    static let shared = McpChildProcesses()

    private let identifiers = Mutex(Set<pid_t>())

    var isEmpty: Bool {
        identifiers.withLock { running in
            running = running.filter(ProcessGroup.isAlive)
            return running.isEmpty
        }
    }

    func insert(_ identifier: pid_t) {
        identifiers.withLock { _ = $0.insert(identifier) }
    }

    func removeIfExited(_ identifier: pid_t) {
        guard !ProcessGroup.isAlive(identifier) else { return }
        identifiers.withLock { _ = $0.remove(identifier) }
    }

    func signalAll(_ signal: Int32) {
        identifiers.withLock { running in
            for identifier in running { ProcessGroup.signal(identifier, signal) }
        }
    }
}
