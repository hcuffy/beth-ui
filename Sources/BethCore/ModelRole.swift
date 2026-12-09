import Foundation

public enum ModelRole: String, CaseIterable, Identifiable, Sendable {
    case session
    case background

    public var id: String { rawValue }

    public var roleName: String {
        switch self {
        case .session: "Launched sessions"
        case .background: "Background runs"
        }
    }

    public var purpose: String {
        switch self {
        case .session:
            "Model for sessions Beth starts in a terminal: Open Claude, the command palette, MCP, plugins, insights and Start task."
        case .background:
            "Model for runs without a terminal: AI resolve in the conflict resolver and the task assistant."
        }
    }

    static let legacyKeyNames: [String: ModelRole] = ["advisor": .session, "worker": .background]
    static let legacyDefaultModelIds: [String: String] = ["advisor": "claude-opus-5-5", "worker": "claude-sonnet-5-5"]
    static let removedKeyNames = ["bulk", "escalation"]
}
