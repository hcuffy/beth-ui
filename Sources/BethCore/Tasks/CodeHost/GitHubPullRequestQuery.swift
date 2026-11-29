import Foundation

enum GitHubPullRequestQuery {
    static let text = """
        query {
          assigned: search(query: "is:open is:pr archived:false assignee:@me", type: ISSUE, first: 50) { nodes { ...pullRequestFields } }
          reviews: search(query: "is:open is:pr archived:false review-requested:@me", type: ISSUE, first: 50) { nodes { ...pullRequestFields } }
        }
        fragment pullRequestFields on SearchResultItem {
          ... on PullRequest {
            number title url isDraft state updatedAt body
            repository { nameWithOwner }
            labels(first: 20) { nodes { name } }
            reviewDecision
            approvals: reviews(states: APPROVED) { totalCount }
            commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
          }
        }
        """

    static func body() throws(TaskClientError) -> Data {
        guard let data = try? JSONEncoder().encode(["query": text]) else { throw .remote(message: "The request is invalid.") }
        return data
    }

    static func items(from data: Data) throws(TaskClientError) -> (assigned: [WorkItem], reviews: [WorkItem]) {
        let answer = try CodeHostJson.decode(GitHubGraphQlAnswer.self, from: data)
        guard let content = answer.data else { throw .remote(message: "GitHub rejected the pull request query.") }
        return (
            content.assigned?.nodes.compactMap { $0.workItem(kind: .changeRequest) } ?? [],
            content.reviews?.nodes.compactMap { $0.workItem(kind: .reviewRequest) } ?? []
        )
    }
}

struct GitHubGraphQlAnswer: Decodable {
    var data: GitHubGraphQlData?
}

struct GitHubGraphQlData: Decodable {
    var assigned: GitHubGraphQlSearch?
    var reviews: GitHubGraphQlSearch?
}

struct GitHubGraphQlSearch: Decodable {
    var nodes: [GitHubPullRequestNode]
}

struct GitHubGraphQlRepository: Decodable {
    var nameWithOwner: String
}

struct GitHubGraphQlLabels: Decodable {
    var nodes: [GitHubLabel]
}

struct GitHubGraphQlCount: Decodable {
    var totalCount: Int
}

struct GitHubGraphQlRollup: Decodable {
    var state: String?
}

struct GitHubGraphQlCommit: Decodable {
    var statusCheckRollup: GitHubGraphQlRollup?
}

struct GitHubGraphQlCommitNode: Decodable {
    var commit: GitHubGraphQlCommit?
}

struct GitHubGraphQlCommits: Decodable {
    var nodes: [GitHubGraphQlCommitNode]
}

struct GitHubPullRequestNode: Decodable {
    var number: Int?
    var title: String?
    var url: String?
    var isDraft: Bool?
    var state: String?
    var updatedAt: String?
    var body: String?
    var repository: GitHubGraphQlRepository?
    var labels: GitHubGraphQlLabels?
    var reviewDecision: String?
    var approvals: GitHubGraphQlCount?
    var commits: GitHubGraphQlCommits?

    func workItem(kind: WorkItemKind) -> WorkItem? {
        guard let number, let title, let url = url.flatMap(CodeHostJson.secureUrl) else { return nil }
        var item = WorkItem(source: .github, kind: kind, identifier: "#\(number)", title: title, url: url)
        item.projectPath = repository?.nameWithOwner
        item.state = (state ?? "").lowercased()
        item.labels = (labels?.nodes ?? []).map(\.name)
        item.body = CodeHostJson.capped(body)
        item.updatedAt = CodeHostJson.date(updatedAt)
        item.isDraft = isDraft ?? false
        item.review = ReviewSummary(approvals: approvals?.totalCount ?? 0, decision: Self.decision(reviewDecision))
        item.checkStatus = Self.checkStatus(commits?.nodes.last?.commit?.statusCheckRollup?.state)
        return item
    }

    static func decision(_ text: String?) -> ReviewDecision? {
        switch text {
        case "APPROVED": .approved
        case "CHANGES_REQUESTED": .changesRequested
        case "REVIEW_REQUIRED": .reviewRequired
        default: nil
        }
    }

    static func checkStatus(_ text: String?) -> CheckStatus? {
        switch text {
        case "SUCCESS": .passed
        case "FAILURE", "ERROR": .failed
        case "PENDING": .running
        case "EXPECTED": .pending
        default: nil
        }
    }
}
