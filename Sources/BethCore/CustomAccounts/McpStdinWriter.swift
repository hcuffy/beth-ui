import Foundation
import Synchronization

final class McpStdinWriter: Sendable {
    private static let pendingPingReplyLimit = 8

    private let handle: FileHandle
    private let queue = DispatchQueue(label: "io.github.hcuffy.beth.mcp-stdin")
    private let pendingPingReplies = Mutex(0)

    init(handle: FileHandle) {
        self.handle = handle
    }

    func write(_ message: Data) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.writeLine(message)) }
        }
    }

    func sendPingReply(_ reply: Data) {
        let hasRoom = pendingPingReplies.withLock { count -> Bool in
            guard count < Self.pendingPingReplyLimit else { return false }
            count += 1
            return true
        }
        guard hasRoom else { return }
        queue.async {
            _ = self.writeLine(reply)
            self.pendingPingReplies.withLock { $0 -= 1 }
        }
    }

    func close() {
        queue.async { try? self.handle.close() }
    }

    private func writeLine(_ message: Data) -> Bool {
        (try? handle.write(contentsOf: message + Data([0x0A]))) != nil
    }
}
