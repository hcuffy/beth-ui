import Foundation
import Observation

@MainActor
@Observable
public final class SessionStopFlow {
    public private(set) var pending: SessionSnapshot?
    public private(set) var failureMessage: String?
    public private(set) var isStopping = false

    @ObservationIgnored private let store: SessionsStore

    public init(store: SessionsStore) {
        self.store = store
    }

    public static func confirmationTitle(for snapshot: SessionSnapshot) -> String {
        "Stop “\(snapshot.title)”?"
    }

    public static func confirmationMessage(for snapshot: SessionSnapshot) -> String {
        let place = snapshot.projectName.isEmpty ? "" : " in \(snapshot.projectName)"
        return
            "Claude\(place) will be asked to exit, and Beth ends it if it does not. Unsaved work in the running turn is lost. The conversation stays and you can resume it."
    }

    public func availability(for snapshot: SessionSnapshot) -> StopAvailability {
        isStopping ? .unavailable("Stopping…") : store.stopAvailability(for: snapshot)
    }

    public func request(_ snapshot: SessionSnapshot) {
        switch availability(for: snapshot) {
        case .available: pending = snapshot
        case .unavailable(let reason): failureMessage = reason
        }
    }

    public func cancel() {
        pending = nil
    }

    public func dismissFailure() {
        failureMessage = nil
    }

    public func confirm(_ snapshot: SessionSnapshot) async {
        pending = nil
        guard !isStopping else { return }
        isStopping = true
        let outcome = await store.stop(snapshot)
        isStopping = false
        if case .failed(let message) = outcome { failureMessage = message }
    }
}
