import Foundation
import Synchronization

final class ProcessSlotGate: Sendable {
    static let shared = ProcessSlotGate(limit: max(8, ProcessInfo.processInfo.activeProcessorCount * 4))

    private struct State {
        var available: Int
        var waiting: [@Sendable () -> Void] = []
    }

    private let state: Mutex<State>

    init(limit: Int) {
        state = Mutex(State(available: limit))
    }

    func acquire(_ onGranted: @escaping @Sendable () -> Void) {
        let isGrantedNow = state.withLock { state -> Bool in
            if state.available > 0 {
                state.available -= 1
                return true
            }
            state.waiting.append(onGranted)
            return false
        }
        if isGrantedNow { onGranted() }
    }

    func release() {
        let next = state.withLock { state -> (@Sendable () -> Void)? in
            guard !state.waiting.isEmpty else {
                state.available += 1
                return nil
            }
            return state.waiting.removeFirst()
        }
        next?()
    }
}
