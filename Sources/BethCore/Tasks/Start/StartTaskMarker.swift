import Foundation

public enum StartTaskMarker {
    public static func markStarted(_ plan: StartTaskPlan, client: (any TaskClient)?) async -> StartTaskStepOutcome {
        guard let client else { return .failed("No token saved for \(plan.item.source.displayName).") }
        do {
            if let linear = client as? LinearClient {
                try await linear.moveToStarted(identifier: plan.item.identifier, stateName: plan.linearStateName)
            } else if let host = client as? any CodeHost {
                guard !plan.label.isEmpty else { return .skipped }
                try await host.addLabel(plan.label, to: plan.item)
            } else {
                return .failed("This source cannot be marked as started.")
            }
            return .succeeded
        } catch {
            return .failed(error.message)
        }
    }
}
