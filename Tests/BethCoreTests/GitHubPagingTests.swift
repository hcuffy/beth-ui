import Foundation
import Testing

@testable import BethCore

struct GitHubPagingTests {
    private func makeClient(transport: RecordingTaskTransport) throws -> GitHubClient {
        try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "test-token", transport: transport))
    }

    private static func issuePage(_ request: URLRequest) -> Int {
        let items = URLComponents(url: request.url ?? URL(fileURLWithPath: "/"), resolvingAgainstBaseURL: false)?.queryItems
        return items?.first { $0.name == "page" }?.value.flatMap { Int($0) } ?? 1
    }

    private static func isIssues(_ request: URLRequest) -> Bool { request.url?.path == "/issues" }

    private static func isGraphQl(_ request: URLRequest) -> Bool { request.url?.path == "/graphql" }

    private static func variables(of request: URLRequest) -> [String: Any] {
        guard let data = request.httpBody, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return json["variables"] as? [String: Any] ?? [:]
    }

    private static func nextNumber(after cursor: String?) -> Int {
        guard let cursor else { return 1 }
        return (Int(cursor.dropFirst("cursor-".count)) ?? 0) + 1
    }

    private func issueRouter(secondPage: @escaping @Sendable () -> TaskHttpResponse) -> RecordingTaskTransport {
        RecordingTaskTransport { request in
            if Self.isGraphQl(request) { return jsonResponse(PagingFixtures.githubGraphQl(assigned: [], reviews: [])) }
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            guard Self.isIssues(request) else { return jsonResponse("{}") }
            if Self.issuePage(request) == 1 {
                return jsonResponse(PagingFixtures.githubIssues([1, 2, 3]), headers: PagingFixtures.githubLink(next: 2))
            }
            return secondPage()
        }
    }

    @Test func issuePagesAreMergedInOrderWithoutDuplicates() async throws {
        let transport = issueRouter { jsonResponse(PagingFixtures.githubIssues([3, 4, 5])) }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2", "#3", "#4", "#5"])
        #expect(!result.isTruncated)
        #expect(result.partialFailure == nil)
        let issueUrls = transport.recorded.filter(Self.isIssues).compactMap { $0.url?.absoluteString }
        #expect(
            issueUrls == [
                "https://api.github.com/issues?filter=assigned&state=open&per_page=50",
                "https://api.github.com/issues?filter=assigned&state=open&per_page=50&page=2",
            ])
    }

    @Test func issueCeilingStopsPagingAndMarksTruncated() async throws {
        let transport = RecordingTaskTransport { request in
            if Self.isGraphQl(request) { return jsonResponse(PagingFixtures.githubGraphQl(assigned: [], reviews: [])) }
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            let page = Self.issuePage(request)
            return jsonResponse(PagingFixtures.githubIssues([page]), headers: PagingFixtures.githubLink(next: page + 1))
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(transport.recorded.filter(Self.isIssues).count == TaskPaging.maxPages)
        #expect(result.isTruncated)
        #expect(result.items.count == TaskPaging.maxPages)
    }

    @Test func failingSecondIssuePageKeepsFirstPage() async throws {
        let transport = issueRouter { jsonResponse("{}", status: 500) }
        let client = try makeClient(transport: transport)
        let result = try await client.fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2", "#3"])
        #expect(result.partialFailure == .http(status: 500))
        #expect(!result.isTruncated)
        #expect(try await client.assignedItems().count == 3)
    }

    @Test func failingFirstIssuePageStillThrows() async throws {
        let transport = RecordingTaskTransport { _ in jsonResponse("{}", status: 429) }
        let client = try makeClient(transport: transport)
        await #expect(throws: TaskClientError.rateLimited) { try await client.fetchAssigned() }
    }

    @Test func pullRequestPagesFollowCursorsAndDropFinishedSearches() async throws {
        let transport = RecordingTaskTransport { request in
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            guard Self.isGraphQl(request) else { return jsonResponse("[]") }
            let variables = Self.variables(of: request)
            switch variables["assignedAfter"] as? String {
            case nil:
                return jsonResponse(PagingFixtures.githubGraphQl(assigned: [1, 2], assignedNext: "cursor-a", reviews: [20], reviewsNext: nil))
            default:
                return jsonResponse(PagingFixtures.githubGraphQl(assigned: [2, 3]))
            }
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2", "#3", "#20"])
        #expect(result.items.map(\.kind) == [.changeRequest, .changeRequest, .changeRequest, .reviewRequest])
        let requests = transport.recorded.filter(Self.isGraphQl)
        #expect(requests.count == 2)
        let second = Self.variables(of: requests[1])
        #expect(second["assignedAfter"] as? String == "cursor-a")
        #expect(second["includeAssigned"] as? Bool == true)
        #expect(second["includeReviews"] as? Bool == false)
    }

    @Test func pullRequestCeilingStopsPagingAndMarksTruncated() async throws {
        let transport = RecordingTaskTransport { request in
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            guard Self.isGraphQl(request) else { return jsonResponse("[]") }
            let count = Self.nextNumber(after: Self.variables(of: request)["assignedAfter"] as? String)
            return jsonResponse(PagingFixtures.githubGraphQl(assigned: [count], assignedNext: "cursor-\(count)", reviews: count == 1 ? [] : nil))
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(transport.recorded.filter(Self.isGraphQl).count == TaskPaging.maxPages)
        #expect(result.isTruncated)
    }

    @Test func failingSecondPullRequestPageKeepsFirstPage() async throws {
        let transport = RecordingTaskTransport { request in
            if request.url?.path == "/notifications" { return jsonResponse("[]") }
            guard Self.isGraphQl(request) else { return jsonResponse("[]") }
            if Self.variables(of: request)["assignedAfter"] == nil {
                return jsonResponse(PagingFixtures.githubGraphQl(assigned: [1, 2], assignedNext: "cursor-a", reviews: []))
            }
            return jsonResponse("{}", status: 502)
        }
        let result = try await makeClient(transport: transport).fetchAssigned()
        #expect(result.items.map(\.identifier) == ["#1", "#2"])
        #expect(result.partialFailure == .http(status: 502))
    }
}
