import Foundation

struct GitLabIssueDetail: Decodable {
    var description: String?
    var state: String?
}

struct GitLabNote: Decodable {
    struct Author: Decodable {
        var username: String
    }

    var id: Int
    var body: String?
    var createdAt: String?
    var author: Author?
    var system: Bool?
}

extension GitLabClient: TaskEditingClient {
    public func details(for item: WorkItem) async throws(TaskClientError) -> TaskDetails {
        let target = try itemTarget(item)
        let detail = try CodeHostJson.decode(GitLabIssueDetail.self, from: try await requester.get(target))
        let notes = try CodeHostJson.decode([GitLabNote].self, from: try await requester.get(target + "/notes?sort=asc&per_page=100"))
        let status = detail.state ?? "opened"
        let option =
            status == "opened" ? TaskStatusOption(id: "close", title: "Close") : TaskStatusOption(id: "reopen", title: "Reopen")
        return TaskDetails(
            description: detail.description ?? "", status: status, statusOptions: status == "merged" ? [] : [option],
            comments: notes.filter { $0.system != true }.map {
                TaskComment(
                    id: String($0.id), author: $0.author?.username ?? "Unknown", body: $0.body ?? "",
                    createdAt: CodeHostJson.date($0.createdAt))
            })
    }

    public func addComment(_ text: String, to item: WorkItem) async throws(TaskClientError) {
        try await send("POST", try itemTarget(item) + "/notes", ["body": text])
    }

    public func updateDescription(_ text: String, of item: WorkItem) async throws(TaskClientError) {
        try await send("PUT", try itemTarget(item), ["description": text])
    }

    public func setStatus(_ option: TaskStatusOption, of item: WorkItem) async throws(TaskClientError) {
        try await send("PUT", try itemTarget(item), ["state_event": option.id])
    }

    private func itemTarget(_ item: WorkItem) throws(TaskClientError) -> String {
        let reference = try item.codeHostNumber()
        let collection = item.kind == .issue ? "issues" : "merge_requests"
        return "/projects/\(CodeHostPath.segment(reference.project))/\(collection)/\(reference.number)"
    }

    private func send(_ method: String, _ target: String, _ fields: [String: String]) async throws(TaskClientError) {
        _ = try await requester.perform(CodeHostRequest(method: method, target: target, body: try TaskRequestBody.encode(fields)))
    }
}
