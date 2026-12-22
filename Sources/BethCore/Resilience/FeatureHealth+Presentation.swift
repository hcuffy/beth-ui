extension FeatureHealth {
    public var report: ErrorReport? {
        switch self {
        case .retrying(let report, _), .faulted(let report): report
        case .running, .paused: nil
        }
    }

    public var faultReport: ErrorReport? {
        if case .faulted(let report) = self { report } else { nil }
    }

    public var isFaulted: Bool {
        if case .faulted = self { true } else { false }
    }

    public var canResume: Bool {
        switch self {
        case .faulted, .paused: true
        case .running, .retrying: false
        }
    }

    public var statusText: String {
        switch self {
        case .running: "Running"
        case .retrying(let report, _): report.message.isEmpty ? "Retrying" : "Retrying: \(report.message)"
        case .faulted(let report): report.message.isEmpty ? "Stopped" : "Stopped: \(report.message)"
        case .paused(.safeMode): "Paused by Safe Mode"
        case .paused(.quarantined): "Paused because Beth quit while starting it"
        case .paused(.user): "Paused"
        }
    }
}

extension ErrorReport {
    public var bannerText: String {
        let text = message.isEmpty ? "\(feature.title) stopped. Copy the report for details." : "\(feature.title) stopped: \(message)"
        return ControlCharacterSanitizer.singleLine(text)
    }
}
