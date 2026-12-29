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

    public init(services: ConnectedServices) {
        self.services = services
    }

    public func setup(of feature: FeatureId) -> FeatureSetup {
        switch feature {
        case .connector: isConnectorEnabled ? .ready : .off
        case .voice: isVoiceEnabled ? .ready : .off
        case .voiceControl: isVoiceControlOn ? .ready : .off
        case .insights: services.isInsightsEnabled ? .ready : .off
        case .slack, .focus, .vacation: services.hasSlack ? .ready : .notSetUp
        case .tasks: services.hasTaskSource ? .ready : .notSetUp
        case .tmetric: services.hasTMetric ? .ready : .notSetUp
        case .mcpServers, .mcpWidgets: services.hasMcpServers ? .ready : .notSetUp
        case .calendar, .helper, .sessions, .projects, .updates, .hotkey, .terminal, .plugins: .ready
        }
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
