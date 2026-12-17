import Foundation

public enum Integration: String, CaseIterable, Identifiable, Sendable {
    case github
    case gitlab
    case linear
    case slack
    case tmetric

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .github: "GitHub"
        case .gitlab: "GitLab"
        case .linear: "Linear"
        case .slack: "Slack"
        case .tmetric: "TMetric"
        }
    }

    public var keychainAccount: String {
        "integration.\(rawValue)"
    }

    public var tokenHint: String {
        switch self {
        case .github:
            "Fine-grained personal access token with read access to issues, pull requests and metadata. Issues read and write is needed only when a label is set under Start task."
        case .gitlab: "Personal access token with the read_api scope. Adding a label under Start task needs the api scope."
        case .linear: "Personal API key from your Linear account settings."
        case .slack:
            "User token (xoxp-) with the user scopes im:read, mpim:read, channels:read, groups:read, search:read and users:read. Message previews also need im:history and mpim:history; without them Beth shows only \"New message\". To also mark items read in Slack when you open them, add im:write, mpim:write, channels:write and groups:write."
        case .tmetric: "Connects through a local MCP time-tracking server. Beth currently works with the TMetric MCP server."
        }
    }

    public var symbolName: String {
        switch self {
        case .github: "chevron.left.forwardslash.chevron.right"
        case .gitlab: "arrow.triangle.branch"
        case .linear: "checklist"
        case .slack: "bubble.left.and.bubble.right"
        case .tmetric: "timer"
        }
    }
}
