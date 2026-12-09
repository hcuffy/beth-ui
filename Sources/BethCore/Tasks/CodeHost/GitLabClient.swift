import Foundation

public struct GitLabClient: CodeHost {
    public let source = TaskSource.gitlab
    public let host: String
    let requester: CodeHostRequester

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
        try await fetchAssigned().items
    }

    public func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        let account = try await currentAccount()
        let reviewer = CodeHostPath.queryValue(account.login)
        let options = "state=opened&per_page=50&with_labels_details=true"
        let lists: [(target: String, kind: WorkItemKind)] = [
            ("/issues?scope=assigned_to_me&\(options)", .issue),
            ("/merge_requests?scope=assigned_to_me&\(options)", .changeRequest),
            ("/merge_requests?reviewer_username=\(reviewer)&\(options)", .reviewRequest),
        ]
        var result = TaskFetchResult(items: [])
        for list in lists {
            let paged = try await fetchAll(list.target)
            result.items += paged.items.compactMap { $0.workItem(kind: list.kind) }
            result.isTruncated = result.isTruncated || paged.isTruncated
            if result.partialFailure == nil { result.partialFailure = paged.failure }
        }
        result.items = CodeHostJson.deduplicated(result.items)
        return result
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

    private func fetchAll(_ target: String) async throws(TaskClientError) -> PagedItems<GitLabIssue> {
        try await TaskPaging.collect(from: 1) { (page) throws(TaskClientError) in
            let path = page == 1 ? target : "\(target)&page=\(page)"
            let response = try await requester.respond(to: CodeHostRequest(method: "GET", target: path, body: nil))
            let items = try CodeHostJson.decode([GitLabIssue].self, from: response.body)
            let next = CodeHostPaging.nextPage(fromHeader: CodeHostPaging.header("x-next-page", in: response))
            return PageOutcome(items: items, next: next.flatMap { $0 > page ? $0 : nil })
        }
    }
}
