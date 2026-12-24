import BethCore

extension AppHelperResponder {
    func timer(_ action: HelperTimerAction) async -> HelperResponse {
        guard dependencies.connectionStatus.services.hasTMetric else { return .failure("TMetric is not connected.") }
        let store = dependencies.tmetricStore
        switch action {
        case .status:
            await store.refreshTimer()
            return Self.status(of: store)
        case .stop:
            await store.stopTimer()
            return Self.outcome(of: store, success: "Timer stopped.")
        case .start(let identifier):
            let note =
                HelperMatching.task(identifier: identifier, in: dependencies.tasksCoordinator.store.items).map(TimerNote.make(for:))
                ?? TimerNote.limited(identifier)
            return Self.response(for: await store.startTimerOutcome(note: note), success: "Timer started: \(note).")
        }
    }

    private static func status(of store: TMetricStore) -> HelperResponse {
        if case .connected = store.state { return .success([store.timer?.menuBarLine() ?? "No timer running."]) }
        return failure(for: store.state)
    }

    private static func outcome(of store: TMetricStore, success: String) -> HelperResponse {
        response(for: TMetricStore.startTimerOutcome(for: store.state), success: success)
    }

    private static func response(for outcome: StartTaskStepOutcome, success: String) -> HelperResponse {
        switch outcome {
        case .succeeded, .skipped: .success([success])
        case .failed(let message): .failure(message)
        }
    }

    private static func failure(for state: TMetricConnectionState) -> HelperResponse {
        switch TMetricStore.startTimerOutcome(for: state) {
        case .failed(let message): .failure(message)
        case .succeeded, .skipped: .failure("The TMetric timer could not be read.")
        }
    }
}
