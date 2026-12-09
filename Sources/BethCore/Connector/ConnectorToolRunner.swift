import Foundation

public enum ConnectorToolError: Error, Equatable, Sendable {
    case rejectedByUser
    case approvalTimedOut
    case approvalNotShown
    case invalidArguments(String)
    case failed
}

public struct ConnectorToolCall: Sendable {
    public var name: String
    public var arguments: JsonValue?
    public var detail: ConnectorDetail
    public var clientName: String?

    public init(name: String, arguments: JsonValue? = nil, detail: ConnectorDetail, clientName: String? = nil) {
        self.name = name
        self.arguments = arguments
        self.detail = detail
        self.clientName = clientName
    }
}

public protocol ConnectorToolRunning: Sendable {
    func run(_ call: ConnectorToolCall) async throws(ConnectorToolError) -> JsonValue
}

public struct ConnectorApprovalRequest: Sendable {
    public var tool: ConnectorTool
    public var summary: String

    public init(tool: ConnectorTool, summary: String) {
        self.tool = tool
        self.summary = summary
    }
}

public struct ConnectorWriteActions: Sendable {
    public var approve: @MainActor @Sendable (ConnectorApprovalRequest) async -> ConnectorApprovalDecision
    public var addTask: @MainActor @Sendable (LocalTaskDraft) throws(LocalTaskError) -> LocalTask

    public init(
        approve: @escaping @MainActor @Sendable (ConnectorApprovalRequest) async -> ConnectorApprovalDecision,
        addTask: @escaping @MainActor @Sendable (LocalTaskDraft) throws(LocalTaskError) -> LocalTask
    ) {
        self.approve = approve
        self.addTask = addTask
    }
}

public struct ConnectorDataSource: Sendable {
    public var liveSessions: @MainActor @Sendable () -> [SessionSnapshot]
    public var today: @MainActor @Sendable () -> ConnectorTodayInput
    public var writes: ConnectorWriteActions

    public init(
        liveSessions: @escaping @MainActor @Sendable () -> [SessionSnapshot], today: @escaping @MainActor @Sendable () -> ConnectorTodayInput,
        writes: ConnectorWriteActions
    ) {
        self.liveSessions = liveSessions
        self.today = today
        self.writes = writes
    }
}

public struct ConnectorToolRunner: ConnectorToolRunning {
    private let data: ConnectorDataSource

    public init(data: ConnectorDataSource) {
        self.data = data
    }

    public func run(_ call: ConnectorToolCall) async throws(ConnectorToolError) -> JsonValue {
        switch call.name {
        case ConnectorTools.getAgentStatus.name:
            return ConnectorAgentStatus.value(from: await data.liveSessions(), detail: call.detail)
        case ConnectorTools.listToday.name:
            return ConnectorTodayBuilder.value(from: await data.today(), detail: call.detail)
        case ConnectorTools.addTask.name:
            return try await addTask(call)
        default:
            throw .failed
        }
    }

    private func addTask(_ call: ConnectorToolCall) async throws(ConnectorToolError) -> JsonValue {
        let parsed = try ConnectorToolArguments.addTask(call.arguments, clientName: call.clientName)
        let draft: LocalTaskDraft
        do {
            draft = try LocalTaskValidator.validated(parsed)
        } catch {
            throw .invalidArguments(error.message)
        }
        let combined = ConnectorApprovalGate.safeSummary(draft.title + " " + (draft.note ?? ""))
        guard combined.count <= ConnectorLimits.addTaskTextLimit else {
            throw .invalidArguments(
                "The title and note together must be at most \(ConnectorLimits.addTaskTextLimit) characters, so the user can read all of it before approving."
            )
        }
        let summary = draft.note.map { "Add task: \(draft.title) — Note: \($0)" } ?? "Add task: \(draft.title)"
        let request = ConnectorApprovalRequest(tool: ConnectorTools.addTask, summary: summary)
        switch await data.writes.approve(request) {
        case .approved: break
        case .rejected: throw .rejectedByUser
        case .timedOut: throw .approvalTimedOut
        case .notShown: throw .approvalNotShown
        }
        do {
            let task = try await data.writes.addTask(draft)
            return .object(["added": .bool(true), "id": .string(task.id), "title": .string(task.title)])
        } catch {
            throw .failed
        }
    }
}
