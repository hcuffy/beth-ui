import Foundation

public enum SessionActivityKind: String, Sendable, Equatable {
    case userPrompt
    case assistantReply
    case toolPending
    case toolResult
}

public struct ConfigDirectory: Sendable, Equatable, Hashable, Identifiable {
    public let path: String
    public let label: String
    public let isDefault: Bool
    public var isReadOnly = false

    public var id: String { path }

    public init(path: String, label: String, isDefault: Bool) {
        self.path = path
        self.label = label
        self.isDefault = isDefault
    }

    public var settingsPath: String { path + "/settings.json" }
}

public struct TranscriptSummary: Sendable, Equatable {
    public var cwd = ""
    public var branch = ""
    public var firstUserText = ""
    public var started: Date?
    public var customTitle = ""
    public var aiTitle = ""
    public var lastActivity: SessionActivityKind?
    public var lastAssistantText = ""
    public var hasRecords = false
    public var hasDamagedLines = false

    public init() {}

    public var isUnreadable: Bool { hasDamagedLines && !hasRecords }

    public var title: String {
        for candidate in [customTitle, aiTitle, firstUserText] where !candidate.isEmpty {
            return candidate
        }
        return isUnreadable ? "(unreadable transcript)" : "(empty conversation)"
    }
}

public struct IndexedSession: Sendable, Equatable, Identifiable {
    public let id: String
    public let config: ConfigDirectory
    public let path: String
    public let modified: Date
    public let summary: TranscriptSummary

    public init(id: String, config: ConfigDirectory, path: String, modified: Date, summary: TranscriptSummary) {
        self.id = id
        self.config = config
        self.path = path
        self.modified = modified
        self.summary = summary
    }
}

public struct SessionSnapshot: Sendable, Equatable, Identifiable {
    public let session: IndexedSession
    public let status: AgentStatus
    public let isLive: Bool
    public let paneId: String?
    public var isPaneAmbiguous = false

    public var id: String { session.id }
    public var title: String { session.summary.title }
    public var cwd: String { session.summary.cwd }
    public var branch: String { session.summary.branch }
    public var configLabel: String { session.config.label }
    public var modified: Date { session.modified }
    public var canResume: Bool { !session.summary.isUnreadable }
    public var lastAssistantText: String { session.summary.lastAssistantText }

    public var projectName: String {
        let name = URL(fileURLWithPath: cwd).lastPathComponent
        return cwd.isEmpty || name == "/" ? "" : name
    }

    public init(session: IndexedSession, status: AgentStatus, isLive: Bool, paneId: String?) {
        self.session = session
        self.status = status
        self.isLive = isLive
        self.paneId = paneId
    }
}

public enum SessionIdentifier {
    public static func isValid(_ value: String) -> Bool {
        value.count == 36 && UUID(uuidString: value) != nil
    }
}
