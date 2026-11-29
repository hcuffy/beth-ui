import Foundation

public struct GitLabClient: CodeHost {
    public let source = TaskSource.gitlab
    public let host: String
    private let requester: CodeHostRequester

    public init(configuration: CodeHostConfiguration) throws(TaskClientError) {
        let base = try CodeHostBase.validated(configuration)
        host = base.host?.lowercased() ?? ""
        requester = CodeHostRequester(
            apiBase: CodeHostBase.trimmed(base) + "/api/v4",
            headers: ["PRIVATE-TOKEN": configuration.token, "Accept": "application/json"],
            transport: configuration.transport
        )
    }

    public func currentAccount() async throws(TaskClientError) -> TaskAccount {
        let user = try CodeHostJson.decode(GitLabUser.self, from: try await requester.get("/user"))
        return TaskAccount(login: user.username, displayName: user.name?.isEmpty == false ? user.name ?? user.username : user.username)
    }

    public func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        let account = try await currentAccount()
        let issues = try await fetch("/issues?scope=assigned_to_me&state=opened&per_page=50")
        let assigned = try await fetch("/merge_requests?scope=assigned_to_me&state=opened&per_page=50")
        let reviewing = try await fetch("/merge_requests?reviewer_username=\(CodeHostPath.queryValue(account.login))&state=opened&per_page=50")
        let items =
            issues.compactMap { $0.workItem(kind: .issue) }
            + assigned.compactMap { $0.workItem(kind: .changeRequest) }
            + reviewing.compactMap { $0.workItem(kind: .reviewRequest) }
        return CodeHostJson.deduplicated(items)
    }

    public func addLabel(_ label: String, to item: WorkItem) async throws(TaskClientError) {
        guard let path = item.projectPath, !path.isEmpty else { throw .remote(message: "The item has no project.") }
        let number = item.identifier.drop { $0 == "#" || $0 == "!" }
        guard !number.isEmpty, number.allSatisfy(\.isNumber) else { throw .remote(message: "The item has no number.") }
        guard let body = try? JSONEncoder().encode(["add_labels": label]) else { throw .remote(message: "The label is invalid.") }
        let collection = item.kind == .issue ? "issues" : "merge_requests"
        let target = "/projects/\(CodeHostPath.segment(path))/\(collection)/\(number)"
        _ = try await requester.perform(CodeHostRequest(method: "PUT", target: target, body: body))
    }

    private func fetch(_ target: String) async throws(TaskClientError) -> [GitLabIssue] {
        try CodeHostJson.decode([GitLabIssue].self, from: try await requester.get(target))
    }
}
