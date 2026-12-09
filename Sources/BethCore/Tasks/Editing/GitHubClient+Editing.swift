import Foundation

struct GitHubIssueDetail: Decodable {
    var body: String?
    var state: String?
}

struct GitHubComment: Decodable {
    struct Author: Decodable {
        var login: String
    }

    var id: Int
    var body: String?
    var createdAt: String?
    var user: Author?
}

extension GitHubClient: TaskEditingClient {
    public func details(for item: WorkItem) async throws(TaskClientError) -> TaskDetails {
        let target = try issueTarget(item)
        let issue = try CodeHostJson.decode(GitHubIssueDetail.self, from: try await requester.get(target))
        let comments = try CodeHostJson.decode([GitHubComment].self, from: try await requester.get(target + "/comments?per_page=100"))
        let status = issue.state ?? "open"
        return TaskDetails(
            description: issue.body ?? "", status: status, statusOptions: Self.statusOptions(from: status, kind: item.kind),
            comments: comments.map {
                TaskComment(
                    id: String($0.id), author: $0.user?.login ?? "Unknown", body: $0.body ?? "", createdAt: CodeHostJson.date($0.createdAt))
            })
    }

    public func addComment(_ text: String, to item: WorkItem) async throws(TaskClientError) {
        try await send("POST", try issueTarget(item) + "/comments", ["body": text])
    }

    public func updateDescription(_ text: String, of item: WorkItem) async throws(TaskClientError) {
        try await send("PATCH", try issueTarget(item), ["body": text])
    }

    public func setStatus(_ option: TaskStatusOption, of item: WorkItem) async throws(TaskClientError) {
        let fields: [String: String] =
            switch option.id {
            case "completed", "not_planned": ["state": "closed", "state_reason": option.id]
            case "closed": ["state": "closed"]
            default: ["state": "open"]
            }
        try await send("PATCH", try issueTarget(item), fields)
    }

    static func statusOptions(from status: String, kind: WorkItemKind) -> [TaskStatusOption] {
        guard status == "open" else { return [TaskStatusOption(id: "open", title: "Reopen")] }
        guard kind == .issue else { return [TaskStatusOption(id: "closed", title: "Close without merging")] }
        return [
            TaskStatusOption(id: "completed", title: "Close as completed"),
            TaskStatusOption(id: "not_planned", title: "Close as not planned"),
        ]
    }

    private func issueTarget(_ item: WorkItem) throws(TaskClientError) -> String {
        let reference = try item.codeHostNumber()
        return "/repos/\(CodeHostPath.segments(reference.project))/issues/\(reference.number)"
    }

    private func send(_ method: String, _ target: String, _ fields: [String: String]) async throws(TaskClientError) {
        _ = try await requester.perform(CodeHostRequest(method: method, target: target, body: try TaskRequestBody.encode(fields)))
    }
}
