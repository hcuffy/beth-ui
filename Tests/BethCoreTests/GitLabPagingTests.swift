import Foundation
import Testing

@testable import BethCore

struct GitLabPagingTests {
    private func makeClient(transport: RecordingTaskTransport) throws -> GitLabClient {
        try GitLabClient(configuration: CodeHostConfiguration(baseUrl: "https://gitlab.example.com", token: "test-token", transport: transport))
    }

    private static func page(of request: URLRequest) -> Int {
        let items = URLComponents(url: request.url ?? URL(fileURLWithPath: "/"), resolvingAgainstBaseURL: false)?.queryItems
        return items?.first { $0.name == "page" }?.value.flatMap { Int($0) } ?? 1
    }

    private static func isIssues(_ request: URLRequest) -> Bool { request.url?.path.hasSuffix("/issues") == true }

    private static func isUser(_ request: URLRequest) -> Bool { request.url?.path.hasSuffix("/user") == true }

    @Test func pagesAreMergedInOrderWithoutDuplicates() async throws {
        let transport = RecordingTaskTransport { request in
            if Self.isUser(request) { return jsonResponse(CodeHostFixtures.gitlabUser) }
            guard Self.isIssues(request) else { return jsonResponse("[]") }
            switch Self.page(of: request) {
            case 1: return jsonResponse(PagingFixtures.gitlabIssues([1, 2]), headers: ["X-Next-Page": "2"])
            case 2: return jsonResponse(PagingFixtures.gitlabIssues([2, 3]), headers: ["x-next-page": "3"])
            default: return jsonResponse(PagingFixtures.gitlabIssues([4]), headers: ["x-next-page": ""])
            }
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2", "#3", "#4"])
        #expect(!result.isTruncated)
        #expect(result.partialFailure == nil)
        let issueUrls = transport.recorded.filter(Self.isIssues).compactMap { $0.url?.absoluteString }
        let base = "https://gitlab.example.com/api/v4/issues?scope=assigned_to_me&state=opened&per_page=50&with_labels_details=true"
        #expect(issueUrls == [base, base + "&page=2", base + "&page=3"])
    }

    @Test func ceilingStopsPagingAndMarksTruncated() async throws {
        let transport = RecordingTaskTransport { request in
            if Self.isUser(request) { return jsonResponse(CodeHostFixtures.gitlabUser) }
            guard Self.isIssues(request) else { return jsonResponse("[]") }
            let page = Self.page(of: request)
            return jsonResponse(PagingFixtures.gitlabIssues([page]), headers: ["x-next-page": "\(page + 1)"])
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(transport.recorded.filter(Self.isIssues).count == TaskPaging.maxPages)
        #expect(result.isTruncated)
        #expect(result.items.count == TaskPaging.maxPages)
    }

    @Test func failingSecondPageKeepsFirstPageAndStillLoadsLaterLists() async throws {
        let transport = RecordingTaskTransport { request in
            if Self.isUser(request) { return jsonResponse(CodeHostFixtures.gitlabUser) }
            guard Self.isIssues(request) else {
                let isReview = request.url?.query?.contains("reviewer_username") == true
                return jsonResponse(isReview ? CodeHostFixtures.gitlabReviewRequests : CodeHostFixtures.gitlabAssignedRequests)
            }
            if Self.page(of: request) == 1 { return jsonResponse(PagingFixtures.gitlabIssues([1, 2]), headers: ["x-next-page": "2"]) }
            return jsonResponse("{}", status: 429)
        }
        let client = try makeClient(transport: transport)
        let result = try await client.fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2", "!3", "!4"])
        #expect(result.partialFailure == .rateLimited)
        #expect(transport.recorded.contains { $0.url?.path.hasSuffix("/merge_requests") == true })
        #expect(try await client.assignedItems().count == 4)
    }

    @Test func failingFirstPageStillThrows() async throws {
        let transport = RecordingTaskTransport { request in
            Self.isUser(request) ? jsonResponse(CodeHostFixtures.gitlabUser) : jsonResponse("{}", status: 500)
        }
        let client = try makeClient(transport: transport)
        await #expect(throws: TaskClientError.http(status: 500)) { try await client.fetchAssigned() }
    }
}
