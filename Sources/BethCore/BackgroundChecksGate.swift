import Foundation
import Observation

@MainActor
@Observable
public final class BackgroundChecksGate {
    public private(set) var isPaused = false
    @ObservationIgnored private var heldStarts: [@MainActor () -> Void] = []

    public init() {}

    public func pause() {
        isPaused = true
    }

    public func run(_ start: @escaping @MainActor () -> Void) {
        guard isPaused else {
            start()
            return
        }
        heldStarts.append(start)
    }

    public func resume() {
        guard isPaused else { return }
        isPaused = false
        let starts = heldStarts
        heldStarts = []
        for start in starts { start() }
    }
}
