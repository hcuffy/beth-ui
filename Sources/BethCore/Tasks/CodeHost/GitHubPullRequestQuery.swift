import Foundation

struct GitHubPullRequestCursor: Sendable {
    var assignedAfter: String?
    var reviewsAfter: String?
    var includesAssigned = true
    var includesReviews = true
}

struct GitHubPullRequestPage {
    var assigned: [WorkItem]
    var reviews: [WorkItem]
    var next: GitHubPullRequestCursor?
}

enum GitHubPullRequestQuery {
    static let text = """
        query($includeAssigned: Boolean!, $includeReviews: Boolean!, $assignedAfter: String, $reviewsAfter: String) {
          assigned: search(query: "is:open is:pr archived:false assignee:@me", type: ISSUE, first: 50, after: $assignedAfter)
            @include(if: $includeAssigned) { nodes { ...pullRequestFields } pageInfo { hasNextPage endCursor } }
          reviews: search(query: "is:open is:pr archived:false review-requested:@me", type: ISSUE, first: 50, after: $reviewsAfter)
            @include(if: $includeReviews) { nodes { ...pullRequestFields } pageInfo { hasNextPage endCursor } }
        }
        fragment pullRequestFields on SearchResultItem {
          ... on PullRequest {
            number title url isDraft state createdAt updatedAt body
            repository { nameWithOwner }
            labels(first: 20) { nodes { name color } }
            reviewDecision
            approvals: reviews(states: APPROVED) { totalCount }
            commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
          }
        }
        """

    private struct Variables: Encodable {
        var includeAssigned: Bool
        var includeReviews: Bool
        var assignedAfter: String?
        var reviewsAfter: String?
    }

    private struct Payload: Encodable {
        var query: String
        var variables: Variables
    }

    static func body(cursor: GitHubPullRequestCursor = GitHubPullRequestCursor()) throws(TaskClientError) -> Data {
        let variables = Variables(
            includeAssigned: cursor.includesAssigned, includeReviews: cursor.includesReviews,
            assignedAfter: cursor.assignedAfter, reviewsAfter: cursor.reviewsAfter)
        guard let data = try? JSONEncoder().encode(Payload(query: text, variables: variables)) else {
            throw .remote(message: "The request is invalid.")
        }
        return data
    }

    static func page(from data: Data, cursor: GitHubPullRequestCursor = GitHubPullRequestCursor()) throws(TaskClientError) -> GitHubPullRequestPage {
        let answer = try CodeHostJson.decode(GitHubGraphQlAnswer.self, from: data)
        guard let content = answer.data else { throw .remote(message: "GitHub rejected the pull request query.") }
        let isMissingAssigned = cursor.includesAssigned && content.assigned == nil
        let isMissingReviews = cursor.includesReviews && content.reviews == nil
        guard !isMissingAssigned, !isMissingReviews else { throw .remote(message: "GitHub returned only part of the pull request list.") }
        let assignedAfter = content.assigned?.nextCursor
        let reviewsAfter = content.reviews?.nextCursor
        let next =
            assignedAfter == nil && reviewsAfter == nil
            ? nil
            : GitHubPullRequestCursor(
                assignedAfter: assignedAfter, reviewsAfter: reviewsAfter, includesAssigned: assignedAfter != nil, includesReviews: reviewsAfter != nil
            )
        return GitHubPullRequestPage(
            assigned: content.assigned?.nodes.compactMap { $0.workItem(kind: .changeRequest) } ?? [],
            reviews: content.reviews?.nodes.compactMap { $0.workItem(kind: .reviewRequest) } ?? [],
            next: next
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

struct GitHubGraphQlPageInfo: Decodable {
    var hasNextPage: Bool?
    var endCursor: String?
}

struct GitHubGraphQlSearch: Decodable {
    var nodes: [GitHubPullRequestNode]
    var pageInfo: GitHubGraphQlPageInfo?

    var nextCursor: String? {
        guard pageInfo?.hasNextPage == true, let cursor = pageInfo?.endCursor, !cursor.isEmpty else { return nil }
        return cursor
    }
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
    var createdAt: String?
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
        item.labelColors = LabelHex.dictionary((labels?.nodes ?? []).map { ($0.name, $0.color) })
        item.createdAt = CodeHostJson.date(createdAt)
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
