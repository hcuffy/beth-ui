import Foundation

enum LinearEditingQueries {
    static let detail = """
        query IssueDetail($id: String!) {
          issue(id: $id) {
            id
            description
            state { id name }
            comments(first: 100) { nodes { id body createdAt user { displayName } } }
            team { states { nodes { id name type position } } }
          }
        }
        """

    static let createComment = """
        mutation CreateComment($input: CommentCreateInput!) {
          commentCreate(input: $input) { success }
        }
        """
}

struct LinearDetailData: Decodable {
    struct Comment: Decodable {
        struct Author: Decodable {
            var displayName: String
        }

        var id: String
        var body: String?
        var createdAt: String?
        var user: Author?
    }

    struct Issue: Decodable {
        struct State: Decodable {
            var id: String
            var name: String
        }

        struct Comments: Decodable {
            var nodes: [Comment]
        }

        struct Team: Decodable {
            struct States: Decodable {
                var nodes: [LinearWorkflowState]
            }

            var states: States
        }

        var id: String
        var description: String?
        var state: State?
        var comments: Comments
        var team: Team
    }

    var issue: Issue?
}

struct LinearCommentData: Decodable {
    var commentCreate: LinearUpdateData.Result
}

extension LinearClient: TaskEditingClient {
    public func details(for item: WorkItem) async throws(TaskClientError) -> TaskDetails {
        let issue = try await issueDetail(item)
        let states = issue.team.states.nodes.sorted { $0.position < $1.position }.filter { $0.id != issue.state?.id }
        let comments = issue.comments.nodes.map {
            TaskComment(
                id: $0.id, author: $0.user?.displayName ?? "Integration", body: $0.body ?? "",
                createdAt: $0.createdAt.flatMap(TMetricTimerParser.parseDate) ?? .distantPast)
        }
        return TaskDetails(
            description: issue.description ?? "", status: issue.state?.name ?? "",
            statusOptions: states.map { TaskStatusOption(id: $0.id, title: $0.name) },
            comments: comments.sorted { $0.createdAt < $1.createdAt })
    }

    public func addComment(_ text: String, to item: WorkItem) async throws(TaskClientError) {
        let issue = try await issueDetail(item)
        let result: LinearCommentData = try await execute(
            query: LinearEditingQueries.createComment, variables: ["input": ["issueId": issue.id, "body": text]])
        guard result.commentCreate.success else { throw .remote(message: "Linear did not add the comment.") }
    }

    public func updateDescription(_ text: String, of item: WorkItem) async throws(TaskClientError) {
        try await update(item, input: ["description": text])
    }

    public func setStatus(_ option: TaskStatusOption, of item: WorkItem) async throws(TaskClientError) {
        try await update(item, input: ["stateId": option.id])
    }

    private func issueDetail(_ item: WorkItem) async throws(TaskClientError) -> LinearDetailData.Issue {
        let data: LinearDetailData = try await execute(query: LinearEditingQueries.detail, variables: ["id": item.identifier])
        guard let issue = data.issue else { throw .remote(message: "The issue was not found.") }
        return issue
    }

    private func update(_ item: WorkItem, input: [String: String]) async throws(TaskClientError) {
        let result: LinearUpdateData = try await execute(
            query: LinearQueries.updateState, variables: ["id": item.identifier, "input": input])
        guard result.issueUpdate.success else { throw .remote(message: "Linear did not change the issue.") }
    }
}
