import Foundation

public struct GitHubClient: CodeHost {
    public let source = TaskSource.github
    public let host: String
    private let requester: CodeHostRequester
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
        let issues = try CodeHostJson.decode(
            [GitHubIssue].self, from: try await requester.get("/issues?filter=assigned&state=open&per_page=50"))
        let answer = try await graphQlRequester.perform(CodeHostRequest(method: "POST", target: "/graphql", body: try GitHubPullRequestQuery.body()))
        let pullRequests = try GitHubPullRequestQuery.items(from: answer)
        let notes = await notificationNotes()
        let items =
            issues.filter { $0.pullRequest == nil }.compactMap { $0.workItem(kind: .issue) }
            + pullRequests.assigned + pullRequests.reviews
        return TaskNoteMerger.merge(notes, into: CodeHostJson.deduplicated(items))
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
