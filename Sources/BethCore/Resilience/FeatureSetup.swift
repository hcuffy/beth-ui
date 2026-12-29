public enum FeatureSetup: Equatable, Sendable {
    case ready
    case off
    case notSetUp
}

public struct FeatureSetupFacts: Sendable {
    public var services: ConnectedServices
    public var isConnectorEnabled = false
    public var isVoiceEnabled = false
    public var isVoiceControlOn = false
    public var isFocusActive = false
    public var isVacationActive = false
    public var hasPinnedWidgets = false

    public init(services: ConnectedServices) {
        self.services = services
    }

    public func setup(of feature: FeatureId) -> FeatureSetup {
        switch feature {
        case .connector: isConnectorEnabled ? .ready : .off
        case .voice: isVoiceEnabled ? .ready : .off
        case .voiceControl: isVoiceControlOn ? .ready : .off
        case .insights: services.isInsightsEnabled ? .ready : .off
        case .slack: services.hasSlack ? .ready : .notSetUp
        case .focus: slackFeature(isOn: isFocusActive)
        case .vacation: slackFeature(isOn: isVacationActive)
        case .tasks: services.hasTaskSource ? .ready : .notSetUp
        case .tmetric: services.hasTMetric ? .ready : .notSetUp
        case .mcpServers: services.hasMcpServers ? .ready : .notSetUp
        case .mcpWidgets: !services.hasMcpServers ? .notSetUp : hasPinnedWidgets ? .ready : .off
        case .calendar: services.hasCalendar ? .ready : .off
        case .helper, .sessions, .projects, .updates, .hotkey, .terminal, .plugins: .ready
        }
    }

    private func slackFeature(isOn: Bool) -> FeatureSetup {
        guard services.hasSlack else { return .notSetUp }
        return isOn ? .ready : .off
    }

    public func statusText(of feature: FeatureId, health: FeatureHealth) -> String {
        guard health == .running else { return health.statusText }
        switch setup(of: feature) {
        case .ready: return health.statusText
        case .off: return "Off"
        case .notSetUp: return "Not set up"
        }
    }
}
