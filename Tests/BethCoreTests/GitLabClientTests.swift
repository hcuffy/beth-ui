import BethCore
import Foundation
import Testing

struct GitLabClientTests {
    private func makeClient(transport: RecordingTaskTransport) throws -> GitLabClient {
        try GitLabClient(configuration: CodeHostConfiguration(baseUrl: "https://gitlab.example.com", token: "test-token", transport: transport))
    }

    private let router = RecordingTaskTransport { request in
        let text = request.url?.absoluteString ?? ""
        if text.contains("reviewer_username") { return jsonResponse(CodeHostFixtures.gitlabReviewRequests) }
        if text.contains("/merge_requests") { return jsonResponse(CodeHostFixtures.gitlabAssignedRequests) }
        if text.contains("/issues") { return jsonResponse(CodeHostFixtures.gitlabIssues) }
        return jsonResponse(CodeHostFixtures.gitlabUser)
    }

    @Test func accountUsesTokenHeader() async throws {
        let account = try await makeClient(transport: router).currentAccount()
        #expect(account == TaskAccount(login: "tester", displayName: "Test User"))
        let request = try #require(router.recorded.first)
        #expect(request.url?.absoluteString == "https://gitlab.example.com/api/v4/user")
        #expect(request.value(forHTTPHeaderField: "PRIVATE-TOKEN") == "test-token")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: ["https://gitlab.example.com/api/v4", "https://gitlab.example.com/api/v4/", "https://gitlab.example.com/"])
    func baseUrlWithApiPathIsNotDoubled(baseUrl: String) async throws {
        let transport = RecordingTaskTransport { _ in jsonResponse(CodeHostFixtures.gitlabUser) }
        let client = try GitLabClient(configuration: CodeHostConfiguration(baseUrl: baseUrl, token: "test-token", transport: transport))
        _ = try await client.currentAccount()
        #expect(transport.recorded.first?.url?.absoluteString == "https://gitlab.example.com/api/v4/user")
    }

    @Test func assignedItemsBuildUrlsAndMap() async throws {
        let items = try await makeClient(transport: router).assignedItems()
        let urls = router.recorded.compactMap { $0.url?.absoluteString }
        #expect(
            urls == [
                "https://gitlab.example.com/api/v4/user",
                "https://gitlab.example.com/api/v4/issues?scope=assigned_to_me&state=opened&per_page=50&with_labels_details=true",
                "https://gitlab.example.com/api/v4/merge_requests?scope=assigned_to_me&state=opened&per_page=50&with_labels_details=true",
                "https://gitlab.example.com/api/v4/merge_requests?reviewer_username=tester&state=opened&per_page=50&with_labels_details=true",
            ])
        #expect(items.count == 3)
        let issue = try #require(items.first { $0.kind == .issue })
        #expect(issue.identifier == "#5")
        #expect(issue.projectPath == "group/sub/repo")
        #expect(issue.labels == ["bug", "ui"])
        let change = try #require(items.first { $0.kind == .changeRequest })
        #expect(change.identifier == "!3")
        #expect(change.checkStatus == .passed)
        #expect(change.isDraft)
        #expect(change.review == nil)
        #expect(issue.isDraft == false)
        let review = try #require(items.first { $0.kind == .reviewRequest })
        #expect(review.identifier == "!4")
        #expect(review.projectPath == "other/tool")
        #expect(review.checkStatus == .running)
    }

    @Test func addLabelEncodesProjectPath() async throws {
        let client = try makeClient(transport: router)
        var item = WorkItem(
            source: .gitlab, kind: .issue, identifier: "#5", title: "T",
            url: try #require(URL(string: "https://gitlab.example.com/group/sub/repo/-/issues/5")))
        item.projectPath = "group/sub/repo"
        try await client.addLabel("doing", to: item)
        let request = try #require(router.recorded.first)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.absoluteString == "https://gitlab.example.com/api/v4/projects/group%2Fsub%2Frepo/issues/5")
        #expect(request.httpBody == Data(#"{"add_labels":"doing"}"#.utf8))
    }

    @Test func statusErrorsMap() async throws {
        let cases: [(Int, TaskClientError)] = [(401, .unauthorized), (403, .forbidden), (429, .rateLimited)]
        for (status, expected) in cases {
            let transport = RecordingTaskTransport { _ in jsonResponse("{}", status: status) }
            let client = try makeClient(transport: transport)
            await #expect(throws: expected) { try await client.assignedItems() }
        }
    }

    @Test func plainHttpBaseIsRejected() {
        let transport = router
        #expect(throws: TaskClientError.invalidBaseUrl) {
            try GitLabClient(configuration: CodeHostConfiguration(baseUrl: "http://gitlab.example.com", token: "test-token", transport: transport))
        }
    }
}
