import Foundation

extension FeatureSupervisor {
    @discardableResult
    public func report(_ error: Error, for feature: FeatureId) -> BreakerDecision {
        guard !(error is CancellationError), !(error is OperationSkipped) else { return .retry(after: .zero) }
        let kind = (error as? any ClassifiedError)?.failureKind ?? .transient
        var breaker = breakers[feature] ?? CircuitBreaker()
        let decision = breaker.recordFailure(kind)
        breakers[feature] = breaker
        let errorReport = makeReport(error, for: feature)
        switch decision {
        case .open:
            record(.faulted(errorReport), for: feature)
        case .retry(let delay):
            record(.retrying(errorReport, nextAttemptAt: environment.now().addingTimeInterval(delay.timeInterval)), for: feature)
        }
        return decision
    }

    private func record(_ health: FeatureHealth, for feature: FeatureId) {
        if case .paused(.user) = faults[feature] { return }
        faults[feature] = health
    }

    private func makeReport(_ error: Error, for feature: FeatureId) -> ErrorReport {
        let message = (error as? any ClassifiedError)?.message ?? error.localizedDescription
        let content = ErrorReport.Content(
            title: "\(feature.title) error", message: message, detail: "Error type: \(String(describing: type(of: error)))")
        let occurrence = ErrorReport.Occurrence(
            occurredAt: environment.now(), appVersion: environment.appVersion, osVersion: environment.osVersion)
        var created = ErrorReport(feature: feature, content: content, occurrence: occurrence)
        if let previous = faults[feature]?.report, previous.title == created.title, previous.message == created.message {
            created.repeatCount = previous.repeatCount + 1
        }
        return created
    }
}

extension Duration {
    var timeInterval: TimeInterval {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
