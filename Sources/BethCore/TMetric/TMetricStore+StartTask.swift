import Foundation

extension TMetricStore {
    public func startTimerOutcome(note: String) async -> StartTaskStepOutcome {
        guard await startTimer(note: note) else { return Self.startTimerOutcome(for: state) }
        return .succeeded
    }

    public func stopTimerOutcome() async -> StartTaskStepOutcome {
        guard await stopTimer() else { return Self.startTimerOutcome(for: state) }
        return .succeeded
    }

    public nonisolated static func startTimerOutcome(for state: TMetricConnectionState) -> StartTaskStepOutcome {
        switch state {
        case .connected: .succeeded
        case .failed(let message): .failed(message)
        case .notLinked: .failed("TMetric is not connected. Connect it in Settings, then Accounts.")
        case .serverMissing: .failed("The linked TMetric server was not found.")
        case .needsConfirmation: .failed("Confirm the TMetric server in Settings, then Accounts.")
        case .idle, .connecting: .failed("The TMetric timer could not be started.")
        }
    }
}
