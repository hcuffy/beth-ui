import Foundation
import Synchronization

final class McpStreamCollector: Sendable {
    private static let errorTailBytes = 32_768
    private static let errorTailLines = 20

    private struct State {
        var lines = McpLineBuffer()
        var errorTail = Data()
        var failure: McpTestError?
        var queuedNotifications = 0
        var isOutputEnded = false
        var isErrorEnded = false
    }

    private struct Line {
        let data: Data
        let isNotification: Bool
    }

    static let notificationCapacity = 64
    private static let errorDrainGraceSeconds = 1.0
    private static let failedWriteGraceSeconds = 5.0

    private let continuation: AsyncStream<Line>.Continuation
    private let state = Mutex(State())
    private let errorEnd = AsyncStream.makeStream(of: Never.self)
    private nonisolated(unsafe) var iterator: AsyncStream<Line>.AsyncIterator

    init() {
        let (lines, continuation) = AsyncStream.makeStream(of: Line.self)
        self.continuation = continuation
        iterator = lines.makeAsyncIterator()
    }

    func nextLine() async -> Data? {
        guard let line = await iterator.next() else { return nil }
        if line.isNotification { state.withLock { $0.queuedNotifications -= 1 } }
        return line.data
    }

    private func enqueue(_ data: Data) {
        let isNotification = Self.isNotification(data)
        if isNotification {
            let hasRoom = state.withLock { state -> Bool in
                guard state.queuedNotifications < Self.notificationCapacity else { return false }
                state.queuedNotifications += 1
                return true
            }
            guard hasRoom else { return }
        }
        continuation.yield(Line(data: data, isNotification: isNotification))
    }

    private static func isNotification(_ data: Data) -> Bool {
        guard let message = try? JSONDecoder().decode(JsonValue.self, from: data), let object = message.objectValue else { return false }
        return object["method"] != nil
    }

    var failure: McpTestError? {
        state.withLock { $0.failure }
    }

    var errorTail: String? {
        let text = state.withLock { String(decoding: $0.errorTail, as: UTF8.self) }
        let tail = text.split(separator: "\n", omittingEmptySubsequences: true).suffix(Self.errorTailLines)
        return tail.isEmpty ? nil : tail.joined(separator: "\n")
    }

    func consumeOutput(_ data: Data) {
        let outcome = state.withLock { state -> Result<[Data], McpTestError> in
            if state.failure != nil { return .success([]) }
            do throws(McpTestError) {
                return .success(try state.lines.append(data))
            } catch {
                state.failure = error
                return .failure(error)
            }
        }
        switch outcome {
        case .success(let lines):
            for line in lines where !line.isEmpty { enqueue(line) }
        case .failure:
            continuation.finish()
        }
    }

    func consumeError(_ data: Data) {
        state.withLock { state in
            state.errorTail.append(data)
            if state.errorTail.count > Self.errorTailBytes {
                state.errorTail = Data(state.errorTail.suffix(Self.errorTailBytes))
            }
        }
    }

    func outputEnded() {
        let isErrorDrained = state.withLock { state -> Bool in
            state.isOutputEnded = true
            return state.isErrorEnded
        }
        if isErrorDrained {
            finishOutput()
            return
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.errorDrainGraceSeconds) { [self] in finishOutput() }
    }

    func errorEnded() {
        let isOutputDone = state.withLock { state -> Bool in
            state.isErrorEnded = true
            return state.isOutputEnded
        }
        errorEnd.continuation.finish()
        if isOutputDone { finishOutput() }
    }

    func waitForErrorEnd() async {
        let timer = Task { [continuation = errorEnd.continuation] in
            try? await Task.sleep(for: .seconds(Self.failedWriteGraceSeconds))
            continuation.finish()
        }
        for await _ in errorEnd.stream {}
        timer.cancel()
    }

    func finishOutput() {
        let rest = state.withLock { $0.lines.flush() }
        if let rest, !rest.isEmpty { enqueue(rest) }
        continuation.finish()
    }
}
