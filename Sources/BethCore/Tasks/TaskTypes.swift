import Foundation

public enum TaskSource: String, CaseIterable, Codable, Sendable {
    case github
    case gitlab
    case linear

    public var displayName: String {
        switch self {
        case .github: "GitHub"
        case .gitlab: "GitLab"
        case .linear: "Linear"
        }
    }

    public var markReadTitle: String? {
        self == .linear ? "Mark read in Linear" : nil
    }

    public var integration: Integration {
        switch self {
        case .github: .github
        case .gitlab: .gitlab
        case .linear: .linear
        }
    }
}

public enum WorkItemKind: String, Codable, Sendable {
    case issue
    case changeRequest
    case reviewRequest
    case notification
}

public enum CheckStatus: String, Codable, Sendable {
    case pending
    case running
    case passed
    case failed
    case canceled
}

public enum ReviewDecision: String, Codable, Sendable {
    case approved
    case changesRequested
    case reviewRequired
}

public struct ReviewSummary: Equatable, Hashable, Codable, Sendable {
    public var approvals: Int
    public var decision: ReviewDecision?

    public init(approvals: Int, decision: ReviewDecision?) {
        self.approvals = approvals
        self.decision = decision
    }
}

public struct WorkItem: Identifiable, Equatable, Hashable, Codable, Sendable {
    public var source: TaskSource
    public var kind: WorkItemKind
    public var identifier: String
    public var title: String
    public var url: URL
    public var projectPath: String?
    public var state: String
    public var labels: [String]
    public var labelColors: [String: String]
    public var priority: String?
    public var createdAt: Date
    public var assignedAt: Date
    public var body: String
    public var updatedAt: Date
    public var checkStatus: CheckStatus?
    public var attention: WorkItemAttention?
    public var isDraft: Bool
    public var review: ReviewSummary?

    public var isPullRequest: Bool { kind == .changeRequest || kind == .reviewRequest }

    public var id: String { "\(source.rawValue):\(kind.rawValue):\(projectPath ?? ""):\(identifier)" }

    public init(source: TaskSource, kind: WorkItemKind, identifier: String, title: String, url: URL) {
        self.source = source
        self.kind = kind
        self.identifier = identifier
        self.title = title
        self.url = url
        self.projectPath = nil
        self.state = ""
        self.labels = []
        self.labelColors = [:]
        self.priority = nil
        self.createdAt = .distantPast
        self.assignedAt = .distantPast
        self.body = ""
        self.updatedAt = .distantPast
        self.checkStatus = nil
        self.attention = nil
        self.isDraft = false
        self.review = nil
    }
}

public enum TaskClientError: Error, Equatable, Sendable {
    case missingToken
    case invalidBaseUrl
    case unauthorized
    case forbidden
    case rateLimited
    case http(status: Int)
    case transport(message: String)
    case decoding(message: String)
    case remote(message: String)

    public var stopsFurtherRequests: Bool {
        switch self {
        case .missingToken, .unauthorized, .forbidden, .rateLimited: true
        default: false
        }
    }

    public var message: String {
        switch self {
        case .missingToken: "No token saved."
        case .invalidBaseUrl: "The base URL is not a valid https URL."
        case .unauthorized: "The token was rejected."
        case .forbidden: "The token lacks a needed permission."
        case .rateLimited: "Rate limited. Try again later."
        case .http(let status): "The server answered with HTTP \(status)."
        case .transport(let message): message
        case .decoding(let message): "Unexpected answer: \(message)"
        case .remote(let message): message
        }
    }
}

public struct TaskAccount: Equatable, Sendable {
    public var login: String
    public var displayName: String

    public init(login: String, displayName: String) {
        self.login = login
        self.displayName = displayName
    }
}

public protocol TaskClient: Sendable {
    var source: TaskSource { get }
    func currentAccount() async throws(TaskClientError) -> TaskAccount
    func assignedItems() async throws(TaskClientError) -> [WorkItem]
    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult
}

public protocol CodeHost: TaskClient {
    var host: String { get }
    func addLabel(_ label: String, to item: WorkItem) async throws(TaskClientError)
}

public struct RemoteRepository: Equatable, Hashable, Sendable {
    public var host: String
    public var path: String

    public init(host: String, path: String) {
        self.host = host
        self.path = path
    }
}
