import Foundation

public enum Integration: String, CaseIterable, Identifiable, Sendable {
    case github
    case gitlab
    case linear
    case slack
    case tmetric

    public var id: String { rawValue }

    public init?(keychainAccount: String) {
        guard let match = Self.allCases.first(where: { $0.keychainAccount == keychainAccount }) else { return nil }
        self = match
    }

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
            "Fine-grained personal access token with read access to issues, pull requests and metadata. "
                + "Editing issues, adding comments and setting a label under Start task need Issues read and write. "
                + "GitHub notifications only load with a classic token that has the notifications scope; "
                + "a classic token also needs the repo scope for private repositories."
        case .gitlab:
            "Personal access token with the read_api scope to list your work. "
                + "Editing issues and merge requests, adding comments and setting a label under Start task need the api scope."
        case .linear:
            "Personal API key from your Linear account settings. It needs write access to edit issues, comment, and move an issue when you start a task."
        case .slack:
            "User token (xoxp-) with the user scopes im:read, mpim:read, channels:read, groups:read, search:read and users:read. "
                + "Message previews also need im:history and mpim:history; without them Beth shows only \"New message\". "
                + "To also mark items read in Slack when you open them, add im:write, mpim:write, channels:write and groups:write. "
                + "Focus auto-reply sends as you and needs chat:write. "
                + "Vacation Mode checks mention threads for your own reply with channels:history, groups:history and mpim:history."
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
