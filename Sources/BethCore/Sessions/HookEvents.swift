import Foundation

public struct HookEvent: Sendable, Equatable {
    public let date: Date
    public let name: String
    public let sessionId: String
    public let notificationType: String
    public let transcriptPath: String

    public init(date: Date, name: String, sessionId: String, notificationType: String = "", transcriptPath: String = "") {
        self.date = date
        self.name = name
        self.sessionId = sessionId
        self.notificationType = notificationType
        self.transcriptPath = transcriptPath
    }
}

public enum HookEventParser {
    public static func parse(line: String) -> HookEvent? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 3, let seconds = TimeInterval(fields[0]), SessionIdentifier.isValid(fields[2]) else { return nil }
        return HookEvent(
            date: Date(timeIntervalSince1970: seconds),
            name: fields[1],
            sessionId: fields[2],
            notificationType: fields.count > 3 ? fields[3] : "",
            transcriptPath: fields.count > 4 ? fields[4] : ""
        )
    }
}

public struct HookSessionState: Sendable, Equatable {
    public var status: AgentStatus?
    public var isClosed: Bool
    public var date: Date
}

public struct HookStateTable: Sendable, Equatable {
    public private(set) var states: [String: HookSessionState] = [:]

    public init() {}

    public mutating func apply(_ event: HookEvent) {
        guard let outcome = Self.outcome(of: event) else { return }
        let existing = states[event.sessionId]
        if let existing, existing.isClosed, !Self.reopens(event, after: existing) { return }
        let date = max(event.date, existing?.date ?? event.date)
        switch outcome {
        case .closed:
            states[event.sessionId] = HookSessionState(status: nil, isClosed: true, date: date)
        case .status(let status):
            states[event.sessionId] = HookSessionState(status: status, isClosed: false, date: date)
        }
    }

    public mutating func apply(_ events: [HookEvent]) {
        events.forEach { apply($0) }
    }

    public mutating func markClosed(sessionId: String, at date: Date) {
        states[sessionId] = HookSessionState(status: nil, isClosed: true, date: max(date, states[sessionId]?.date ?? date))
    }

    public subscript(sessionId: String) -> HookSessionState? {
        states[sessionId]
    }

    private static func reopens(_ event: HookEvent, after closed: HookSessionState) -> Bool {
        event.name == "SessionStart" && event.date > closed.date
    }

    private enum Outcome {
        case closed
        case status(AgentStatus)
    }

    private static func outcome(of event: HookEvent) -> Outcome? {
        switch event.name {
        case "SessionStart": .status(.idle)
        case "UserPromptSubmit", "PostToolUse": .status(.working)
        case "Stop": .status(.waitingForReply)
        case "SessionEnd": .closed
        case "Notification":
            switch event.notificationType {
            case "permission_prompt": .status(.needsPermission)
            case "auth_success": nil
            default: .status(.waitingForReply)
            }
        default: nil
        }
    }
}
