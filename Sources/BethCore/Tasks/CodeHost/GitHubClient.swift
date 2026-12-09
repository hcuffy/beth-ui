import Foundation

public struct GitHubClient: CodeHost {
    public let source = TaskSource.github
    public let host: String
    let requester: CodeHostRequester
    private let graphQlRequester: CodeHostRequester

    public init(configuration: CodeHostConfiguration) throws(TaskClientError) {
        let base = try CodeHostBase.validated(configuration)
        let hostName = base.host?.lowercased() ?? ""
        host = hostName
        let apiBase = hostName == "github.com" || hostName == "www.github.com" ? "https://api.github.com" : CodeHostBase.trimmed(base) + "/api/v3"
        let graphQlBase = apiBase == "https://api.github.com" ? apiBase : CodeHostBase.trimmed(base) + "/api"
        let headers = [
            "Authorization": "Bearer \(configuration.token)",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
        ]
        requester = CodeHostRequester(apiBase: apiBase, headers: headers, transport: configuration.transport)
        graphQlRequester = CodeHostRequester(apiBase: graphQlBase, headers: headers, transport: configuration.transport)
    }

    public func currentAccount() async throws(TaskClientError) -> TaskAccount {
        let user = try CodeHostJson.decode(GitHubUser.self, from: try await requester.get("/user"))
        return TaskAccount(login: user.login, displayName: user.name?.isEmpty == false ? user.name ?? user.login : user.login)
    }

    public func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        try await fetchAssigned().items
    }

    public func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        let issues = try await fetchIssues()
        var result = TaskFetchResult(items: [], isTruncated: issues.isTruncated, partialFailure: issues.failure)
        let pullRequests = try await fetchPullRequests()
        result.isTruncated = result.isTruncated || pullRequests.isTruncated
        result.partialFailure = result.partialFailure ?? pullRequests.failure
        let notes = await notificationNotes()
        let pullRequestItems =
            pullRequests.items.filter { $0.kind == .changeRequest } + pullRequests.items.filter { $0.kind == .reviewRequest }
        let items = issues.items.filter { $0.pullRequest == nil }.compactMap { $0.workItem(kind: .issue) } + pullRequestItems
        result.items = TaskNoteMerger.merge(notes, into: CodeHostJson.deduplicated(items))
        return result
    }

    private func fetchIssues() async throws(TaskClientError) -> PagedItems<GitHubIssue> {
        let target = "/issues?filter=assigned&state=open&per_page=50"
        return try await TaskPaging.collect(from: 1) { (page) throws(TaskClientError) in
            let path = page == 1 ? target : "\(target)&page=\(page)"
            let response = try await requester.respond(to: CodeHostRequest(method: "GET", target: path, body: nil))
            let items = try CodeHostJson.decode([GitHubIssue].self, from: response.body)
            let next = CodeHostPaging.nextPage(fromLink: CodeHostPaging.header("link", in: response))
            return PageOutcome(items: items, next: next.flatMap { $0 > page ? $0 : nil })
        }
    }

    private func fetchPullRequests() async throws(TaskClientError) -> PagedItems<WorkItem> {
        try await TaskPaging.collect(from: GitHubPullRequestCursor()) { (cursor) throws(TaskClientError) in
            let call = CodeHostRequest(method: "POST", target: "/graphql", body: try GitHubPullRequestQuery.body(cursor: cursor))
            let page = try GitHubPullRequestQuery.page(from: try await graphQlRequester.perform(call))
            return PageOutcome(items: page.assigned + page.reviews, next: page.next)
        }
    }

    private func notificationNotes() async -> [TaskNote] {
        guard let data = try? await requester.get("/notifications?per_page=50") else { return [] }
        return (try? GitHubNotification.notes(from: data)) ?? []
    }

    public func addLabel(_ label: String, to item: WorkItem) async throws(TaskClientError) {
        guard let path = item.projectPath, !path.isEmpty else { throw .remote(message: "The item has no repository.") }
        let number = item.identifier.drop { $0 == "#" }
        guard !number.isEmpty, number.allSatisfy(\.isNumber) else { throw .remote(message: "The item has no number.") }
        guard let body = try? JSONEncoder().encode(["labels": [label]]) else { throw .remote(message: "The label is invalid.") }
        let target = "/repos/\(CodeHostPath.segments(path))/issues/\(number)/labels"
        _ = try await requester.perform(CodeHostRequest(method: "POST", target: target, body: body))
    }
}
