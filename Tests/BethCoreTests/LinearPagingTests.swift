import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class ScriptedLinearTransport: TaskHttpTransport, Sendable {
    private let script: @Sendable (Int) -> TaskHttpResponse
    private let storage = Mutex<[URLRequest]>([])

    init(_ script: @escaping @Sendable (Int) -> TaskHttpResponse) {
        self.script = script
    }

    var requests: [URLRequest] { storage.withLock { $0 } }

    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        let index = storage.withLock { requests -> Int in
            requests.append(request)
            return requests.count - 1
        }
        return script(index)
    }
}

struct LinearPagingTests {
    private func ok(_ json: String) -> TaskHttpResponse {
        TaskHttpResponse(status: 200, body: Data(json.utf8))
    }

    private func after(in request: URLRequest) -> String? {
        guard let data = request.httpBody, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (json["variables"] as? [String: Any])?["after"] as? String
    }

    private func assignedRequests(_ transport: ScriptedLinearTransport) -> [URLRequest] {
        transport.requests.filter { String(decoding: $0.httpBody ?? Data(), as: UTF8.self).contains("AssignedIssues") }
    }

    @Test func pagesAreMergedInOrderWithoutDuplicates() async throws {
        let transport = ScriptedLinearTransport { index in
            switch index {
            case 0: self.ok(PagingFixtures.linearIssues([1, 2], next: "cursor-1"))
            case 1: self.ok(PagingFixtures.linearIssues([2, 3], next: "cursor-2"))
            case 2: self.ok(PagingFixtures.linearIssues([4]))
            default: self.ok(#"{"data":{"notifications":{"nodes":[]}}}"#)
            }
        }
        let result = try await LinearClient(token: "test-token", transport: transport).fetchAssigned()
        #expect(result.items.map(\.identifier) == ["ABC-1", "ABC-2", "ABC-3", "ABC-4"])
        #expect(!result.isTruncated)
        #expect(result.partialFailure == nil)
        let requests = assignedRequests(transport)
        #expect(requests.map { after(in: $0) } == [nil, "cursor-1", "cursor-2"])
    }

    @Test func ceilingStopsPagingAndMarksTruncated() async throws {
        let transport = ScriptedLinearTransport { index in
            index < TaskPaging.maxPages
                ? self.ok(PagingFixtures.linearIssues([index], next: "cursor-\(index)"))
                : self.ok(#"{"data":{"notifications":{"nodes":[]}}}"#)
        }
        let result = try await LinearClient(token: "test-token", transport: transport).fetchAssigned()
        #expect(assignedRequests(transport).count == TaskPaging.maxPages)
        #expect(result.isTruncated)
        #expect(result.items.count == TaskPaging.maxPages)
    }

    @Test func failingSecondPageKeepsFirstPage() async throws {
        let transport = ScriptedLinearTransport { index in
            switch index {
            case 0: self.ok(PagingFixtures.linearIssues([1, 2], next: "cursor-1"))
            case 1: TaskHttpResponse(status: 429, body: Data())
            default: self.ok(#"{"data":{"notifications":{"nodes":[]}}}"#)
            }
        }
        let client = LinearClient(token: "test-token", transport: transport)
        let result = try await client.fetchAssigned()
        #expect(result.items.map(\.identifier) == ["ABC-1", "ABC-2"])
        #expect(result.partialFailure == .rateLimited)
    }

    @Test func failingFirstPageStillThrows() async {
        let transport = ScriptedLinearTransport { _ in TaskHttpResponse(status: 500, body: Data()) }
        await #expect(throws: TaskClientError.http(status: 500)) {
            try await LinearClient(token: "test-token", transport: transport).fetchAssigned()
        }
    }
}
