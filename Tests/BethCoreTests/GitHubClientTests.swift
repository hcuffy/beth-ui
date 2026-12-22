import BethCore
import Foundation
import Testing

struct GitHubClientTests {
    private func makeClient(baseUrl: String = "https://github.com", transport: RecordingTaskTransport) throws -> GitHubClient {
        try GitHubClient(configuration: CodeHostConfiguration(baseUrl: baseUrl, token: "test-token", transport: transport))
    }

    private let router = RecordingTaskTransport { request in
        let path = request.url?.absoluteString ?? ""
        if path.hasSuffix("/graphql") { return jsonResponse(CodeHostFixtures.githubGraphQl) }
        if path.contains("/notifications") { return jsonResponse(CodeHostFixtures.githubNotifications) }
        if path.contains("/issues?") { return jsonResponse(CodeHostFixtures.githubIssues) }
        return jsonResponse(CodeHostFixtures.githubUser)
    }

    @Test func accountUsesUserEndpointAndHeaders() async throws {
        let client = try makeClient(transport: router)
        let account = try await client.currentAccount()
        #expect(account == TaskAccount(login: "octo", displayName: "Octo Cat"))
        let request = try #require(router.recorded.first)
        #expect(request.url?.absoluteString == "https://api.github.com/user")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2022-11-28")
    }

    @Test func assignedItemsBuildUrlsAndMap() async throws {
        let client = try makeClient(transport: router)
        let items = try await client.assignedItems()
        let urls = router.recorded.compactMap { $0.url?.absoluteString }
        #expect(
            urls == [
                "https://api.github.com/issues?filter=assigned&state=open&per_page=50",
                "https://api.github.com/graphql",
                "https://api.github.com/notifications?participating=true&per_page=50",
                "https://api.github.com/notifications?per_page=50",
                "https://api.github.com/graphql",
            ])
        let graphQl = try #require(router.recorded.first { $0.url?.path == "/graphql" })
        #expect(graphQl.httpMethod == "POST")
        #expect(graphQl.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        let sent = String(decoding: try #require(graphQl.httpBody), as: UTF8.self)
        #expect(sent.contains("assignee:@me"))
        #expect(sent.contains("review-requested:@me"))
        #expect(items.filter { $0.kind != .notification }.count == 5)
        let issue = try #require(items.first { $0.identifier == "#12" })
        #expect(issue.kind == .issue)
        #expect(issue.projectPath == "example/app")
        #expect(issue.labels == ["bug"])
        #expect(issue.title == "Fix login")
        #expect(issue.updatedAt == ISO8601DateFormatter().date(from: "2026-01-02T03:04:05Z"))
        #expect(items.first { $0.identifier == "#7" }?.kind == .changeRequest)
        #expect(items.first { $0.identifier == "#9" }?.kind == .reviewRequest)
    }

    @Test func notificationsAreMappedToWebLinksAndSkipCoveredReasons() async throws {
        let items = try await makeClient(transport: router).assignedItems().filter { $0.kind == .notification }
        #expect(items.map(\.identifier) == ["#31", "CI", "abcdef1"])
        let mention = try #require(items.first { $0.identifier == "#31" })
        #expect(mention.url.absoluteString == "https://github.com/example/app/issues/31")
        #expect(mention.state == "Mentioned")
        #expect(mention.projectPath == "example/app")
        #expect(mention.title == "Discuss caching")
        #expect(mention.updatedAt == ISO8601DateFormatter().date(from: "2026-02-03T04:05:06Z"))
        #expect(items.first { $0.identifier == "CI" }?.url.absoluteString == "https://github.com/example/app/actions")
        #expect(items.first { $0.identifier == "abcdef1" }?.url.absoluteString == "https://github.com/example/app/commit/abcdef1234567")
        #expect(!items.contains { $0.title == "Already in review requests" })
        #expect(!items.contains { $0.title == "Fix the build" })
    }

    @Test func commentNotificationAttachesToAssignedPullRequest() async throws {
        let items = try await makeClient(transport: router).assignedItems()
        let assigned = try #require(items.first { $0.identifier == "#7" && $0.kind == .changeRequest })
        #expect(assigned.attention?.reasons == [.newComment])
        #expect(assigned.attention?.notificationIds == ["github-thread:6"])
        #expect(!items.contains { $0.kind == .notification && $0.identifier == "#7" })
    }

    @Test func unrelatedNotificationStaysStandalone() async throws {
        let items = try await makeClient(transport: router).assignedItems()
        let mention = try #require(items.first { $0.kind == .notification && $0.identifier == "#31" })
        #expect(mention.state == "Mentioned")
        #expect(mention.attention?.reasons == [.newComment])
        #expect(mention.attention?.notificationIds == ["github-thread:1"])
    }

    @Test func notificationsForbiddenStillLoadsItems() async throws {
        let transport = RecordingTaskTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.hasSuffix("/graphql") { return jsonResponse(CodeHostFixtures.githubGraphQl) }
            if path.contains("/notifications") { return jsonResponse(#"{"message":"Forbidden"}"#, status: 403) }
            return jsonResponse(CodeHostFixtures.githubIssues)
        }
        let items = try await makeClient(transport: transport).assignedItems()
        #expect(items.filter { $0.kind != .notification }.count == 5)
        #expect(!items.contains { $0.kind == .notification })
        #expect(!items.contains { $0.attention != nil })
    }

    @Test func pullRequestsMapDraftReviewAndChecks() async throws {
        let items = try await makeClient(transport: router).assignedItems()
        let approved = try #require(items.first { $0.identifier == "#7" })
        #expect(approved.review == ReviewSummary(approvals: 2, decision: .approved))
        #expect(approved.checkStatus == .failed)
        #expect(approved.isDraft == false)
        #expect(approved.projectPath == "example/app")
        #expect(approved.state == "open")
        #expect(approved.labels == ["feature"])
        let draft = try #require(items.first { $0.identifier == "#8" })
        #expect(draft.isDraft)
        #expect(draft.review == ReviewSummary(approvals: 0, decision: nil))
        #expect(draft.checkStatus == nil)
        let review = try #require(items.first { $0.identifier == "#9" })
        #expect(review.review?.decision == .changesRequested)
        #expect(review.checkStatus == .running)
        #expect(items.first { $0.kind == .issue }?.isDraft == false)
    }

    @Test func issuesListDropsPullRequests() async throws {
        let items = try await makeClient(transport: router).assignedItems()
        #expect(items.filter { $0.kind == .issue }.map(\.identifier) == ["#12"])
    }

    @Test func graphQlErrorsOnlyAnswerIsRejectedWithoutServerText() async throws {
        let transport = RecordingTaskTransport { request in
            request.url?.path.hasSuffix("/graphql") == true
                ? jsonResponse(CodeHostFixtures.githubGraphQlErrors) : jsonResponse(CodeHostFixtures.githubIssues)
        }
        let client = try makeClient(transport: transport)
        await #expect(throws: TaskClientError.remote(message: "GitHub rejected the pull request query.")) { try await client.assignedItems() }
    }

    @Test func enterpriseGraphQlUsesApiGraphql() async throws {
        let client = try makeClient(baseUrl: "https://ghe.example.com", transport: router)
        _ = try await client.assignedItems()
        #expect(router.recorded.contains { $0.url?.absoluteString == "https://ghe.example.com/api/graphql" })
        #expect(router.recorded.contains { $0.url?.absoluteString == "https://ghe.example.com/api/v3/notifications?per_page=50" })
    }

    @Test func longBodiesAreCapped() async throws {
        let long = String(repeating: "a", count: 6000)
        let json = """
            [{"number":1,"title":"T","html_url":"https://github.com/example/app/issues/1","body":"\(long)"}]
            """
        let transport = RecordingTaskTransport { request in
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            return jsonResponse(request.url?.path == "/graphql" ? #"{"data":{"assigned":{"nodes":[]},"reviews":{"nodes":[]}}}"# : json)
        }
        let items = try await makeClient(transport: transport).assignedItems()
        #expect(items.first?.body.count == 4000)
    }

    @Test func enterpriseBaseUsesApiV3() async throws {
        let client = try makeClient(baseUrl: "https://ghe.example.com/", transport: router)
        _ = try await client.currentAccount()
        #expect(router.recorded.first?.url?.absoluteString == "https://ghe.example.com/api/v3/user")
        #expect(client.host == "ghe.example.com")
    }

    @Test func addLabelPostsBody() async throws {
        let client = try makeClient(transport: router)
        var item = WorkItem(
            source: .github, kind: .issue, identifier: "#12", title: "T", url: try #require(URL(string: "https://github.com/example/app/issues/12")))
        item.projectPath = "example/app"
        try await client.addLabel("in progress", to: item)
        let request = try #require(router.recorded.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://api.github.com/repos/example/app/issues/12/labels")
        #expect(request.httpBody == Data(#"{"labels":["in progress"]}"#.utf8))
    }

    @Test func statusErrorsMap() async throws {
        let cases: [(Int, TaskClientError)] = [(401, .unauthorized), (403, .forbidden), (429, .rateLimited), (500, .http(status: 500))]
        for (status, expected) in cases {
            let transport = RecordingTaskTransport { _ in jsonResponse("{}", status: status) }
            let client = try makeClient(transport: transport)
            await #expect(throws: expected) { try await client.currentAccount() }
        }
    }

    @Test func invalidBaseAndMissingTokenAreRejected() {
        let transport = router
        #expect(throws: TaskClientError.invalidBaseUrl) {
            try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "http://github.com", token: "test-token", transport: transport))
        }
        #expect(throws: TaskClientError.missingToken) {
            try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "", transport: transport))
        }
    }

    @Test func errorsDoNotContainToken() async throws {
        let transport = RecordingTaskTransport { _ in jsonResponse("not json test-token") }
        let client = try makeClient(transport: transport)
        do {
            _ = try await client.currentAccount()
            Issue.record("expected failure")
        } catch {
            #expect(!error.message.contains("test-token"))
        }
    }
}
