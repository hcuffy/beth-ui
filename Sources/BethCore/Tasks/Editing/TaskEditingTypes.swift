import Foundation

public struct TaskComment: Identifiable, Equatable, Sendable {
    public var id: String
    public var author: String
    public var body: String
    public var createdAt: Date

    public init(id: String, author: String, body: String, createdAt: Date) {
        self.id = id
        self.author = author
        self.body = body
        self.createdAt = createdAt
    }
}

public struct TaskStatusOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

public struct TaskDetails: Equatable, Sendable {
    public var description: String
    public var status: String
    public var statusOptions: [TaskStatusOption]
    public var comments: [TaskComment]

    public init(description: String, status: String, statusOptions: [TaskStatusOption], comments: [TaskComment]) {
        self.description = description
        self.status = status
        self.statusOptions = statusOptions
        self.comments = comments
    }
}

public protocol TaskEditingClient: TaskClient {
    func details(for item: WorkItem) async throws(TaskClientError) -> TaskDetails
    func addComment(_ text: String, to item: WorkItem) async throws(TaskClientError)
    func updateDescription(_ text: String, of item: WorkItem) async throws(TaskClientError)
    func setStatus(_ option: TaskStatusOption, of item: WorkItem) async throws(TaskClientError)
}

extension WorkItem {
    public var isEditable: Bool { kind != .notification }

    func codeHostNumber() throws(TaskClientError) -> (project: String, number: String) {
        let number = identifier.drop { $0 == "#" || $0 == "!" }
        guard let project = projectPath, !project.isEmpty, !number.isEmpty, number.allSatisfy(\.isNumber) else {
            throw .remote(message: "Beth cannot tell which project this item belongs to.")
        }
        return (project, String(number))
    }
}

enum TaskRequestBody {
    static func encode(_ fields: [String: String]) throws(TaskClientError) -> Data {
        guard let data = try? JSONEncoder().encode(fields) else { throw .remote(message: "The text could not be sent.") }
        return data
    }
}
