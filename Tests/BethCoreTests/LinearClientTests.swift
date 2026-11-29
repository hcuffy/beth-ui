import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FakeLinearTransport: TaskHttpTransport, Sendable {
    private let responses: Mutex<[TaskHttpResponse]>
    private let storage = Mutex<[URLRequest]>([])

    init(_ responses: [TaskHttpResponse]) {
        self.responses = Mutex(responses)
    }

    var requests: [URLRequest] { storage.withLock { $0 } }

    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        storage.withLock { $0.append(request) }
        return responses.withLock { $0.isEmpty ? TaskHttpResponse(status: 500, body: Data()) : $0.removeFirst() }
    }
}

struct LinearClientTests {
    private func ok(_ json: String, status: Int = 200) -> TaskHttpResponse {
        TaskHttpResponse(status: status, body: Data(json.utf8))
    }

    private func body(of request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private let issuesJson = """
        {"data":{"viewer":{"assignedIssues":{"nodes":[
        {"identifier":"ABC-12","title":"Add export","url":"https://linear.app/example/issue/ABC-12","description":"Body text",
         "updatedAt":"2026-03-01T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},
         "labels":{"nodes":[{"name":"Bug"},{"name":"Backend"}]},"team":{"key":"ABC","name":"Example Team"}},
        {"identifier":"ABC-13","title":"No body","url":"https://linear.app/example/issue/ABC-13","description":null,
         "updatedAt":"2026-03-02T09:00:00.000Z","state":{"name":"In Review","type":"started"},
         "labels":{"nodes":[]},"team":{"key":"ABC","name":"Example Team"}}]}}}}
        """

    @Test func accountUsesDisplayNameAndNeverTheEmail() async throws {
        let json = #"{"data":{"viewer":{"id":"u1","name":"Example Person","displayName":"example","email":"person@example.com"}}}"#
        let transport = FakeLinearTransport([ok(json)])
        let account = try await LinearClient(token: "test-token", transport: transport).currentAccount()
        #expect(account == TaskAccount(login: "example", displayName: "Example Person"))
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "https://api.linear.app/graphql")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "test-token")
    }

    @Test func assignedItemsSendsVariablesAndMapsFields() async throws {
        let transport = FakeLinearTransport([ok(issuesJson)])
        let items = try await LinearClient(token: "test-token", transport: transport).assignedItems()
        #expect(items.count == 2)
        let first = items[0]
        #expect(first.identifier == "ABC-12")
        #expect(first.projectPath == "ABC")
        #expect(first.state == "Todo")
        #expect(first.labels == ["Bug", "Backend"])
        #expect(first.body == "Body text")
        #expect(first.source == .linear)
        #expect(first.updatedAt > .distantPast)
        #expect(items[1].body.isEmpty)
        let sent = try body(of: try #require(transport.requests.first))
        let query = try #require(sent["query"] as? String)
        #expect(query.contains("first: 50"))
        #expect(query.contains("$filter"))
        #expect(!query.contains("completed"))
        let variables = try #require(sent["variables"] as? [String: Any])
        let filter = try #require(variables["filter"] as? [String: Any])
        #expect(String(describing: filter).contains("completed"))
        #expect(String(describing: filter).contains("canceled"))
    }

    @Test func bodyIsCappedAtFourThousandCharacters() async throws {
        let long = String(repeating: "a", count: 5000)
        let json = issuesJson.replacingOccurrences(of: "Body text", with: long)
        let items = try await LinearClient(token: "test-token", transport: FakeLinearTransport([ok(json)])).assignedItems()
        #expect(items[0].body.count == 4000)
    }

    @Test func graphqlErrorsBecomeRemoteErrors() async {
        let transport = FakeLinearTransport([ok(#"{"errors":[{"message":"Something broke"}]}"#)])
        await #expect(throws: TaskClientError.remote(message: "Something broke")) {
            try await LinearClient(token: "test-token", transport: transport).assignedItems()
        }
    }

    @Test func authErrorOnHttp400BecomesUnauthorized() async {
        let json = #"{"errors":[{"message":"Authentication required","extensions":{"code":"AUTHENTICATION_ERROR"}}]}"#
        let transport = FakeLinearTransport([ok(json, status: 400)])
        await #expect(throws: TaskClientError.unauthorized) {
            try await LinearClient(token: "bad", transport: transport).currentAccount()
        }
    }

    @Test func otherHttp400WithErrorsIsRemote() async {
        let transport = FakeLinearTransport([ok(#"{"errors":[{"message":"Bad query"}]}"#, status: 400)])
        await #expect(throws: TaskClientError.remote(message: "Bad query")) {
            try await LinearClient(token: "test-token", transport: transport).currentAccount()
        }
    }

    @Test func missingTokenAndServerErrors() async {
        await #expect(throws: TaskClientError.missingToken) {
            try await LinearClient(token: "", transport: FakeLinearTransport([])).currentAccount()
        }
        await #expect(throws: TaskClientError.http(status: 500)) {
            try await LinearClient(token: "test-token", transport: FakeLinearTransport([ok("{}", status: 500)])).currentAccount()
        }
    }

    @Test func moveToStartedPicksTheLowestPositionStartedState() async throws {
        let states = """
            {"data":{"issue":{"id":"issue-uuid","team":{"states":{"nodes":[
            {"id":"s-done","name":"Done","type":"completed","position":5},
            {"id":"s-review","name":"In Review","type":"started","position":3},
            {"id":"s-progress","name":"In Progress","type":"started","position":2},
            {"id":"s-todo","name":"Todo","type":"unstarted","position":1}]}}}}}
            """
        let transport = FakeLinearTransport([ok(states), ok(#"{"data":{"issueUpdate":{"success":true}}}"#)])
        try await LinearClient(token: "test-token", transport: transport).moveToStarted(identifier: "ABC-12")
        #expect(transport.requests.count == 2)
        let first = try body(of: transport.requests[0])
        #expect((first["variables"] as? [String: Any])?["id"] as? String == "ABC-12")
        let second = try body(of: transport.requests[1])
        let query = try #require(second["query"] as? String)
        #expect(query.contains("issueUpdate"))
        #expect(!query.contains("s-progress"))
        let variables = try #require(second["variables"] as? [String: Any])
        #expect(variables["id"] as? String == "issue-uuid")
        #expect((variables["input"] as? [String: Any])?["stateId"] as? String == "s-progress")
    }

    @Test func moveToStartedUsesTheConfiguredStateName() async throws {
        let states = """
            {"data":{"issue":{"id":"issue-uuid","team":{"states":{"nodes":[
            {"id":"s-progress","name":"In Progress","type":"started","position":2},
            {"id":"s-doing","name":"Doing","type":"unstarted","position":1}]}}}}}
            """
        let transport = FakeLinearTransport([ok(states), ok(#"{"data":{"issueUpdate":{"success":true}}}"#)])
        try await LinearClient(token: "test-token", transport: transport).moveToStarted(identifier: "ABC-12", stateName: "  doing ")
        let variables = try #require(try body(of: transport.requests[1])["variables"] as? [String: Any])
        #expect((variables["input"] as? [String: Any])?["stateId"] as? String == "s-doing")
    }

    @Test func moveToStartedWithAWrongNameFailsClearlyAndMovesNothing() async {
        let states = """
            {"data":{"issue":{"id":"i","team":{"states":{"nodes":[
            {"id":"a","name":"Todo","type":"unstarted","position":1},
            {"id":"b","name":"In Progress","type":"started","position":2}]}}}}}
            """
        let transport = FakeLinearTransport([ok(states)])
        let message = "This team has no state named \"Working\". Available states: Todo, In Progress. Fix the name in Settings → Start task."
        await #expect(throws: TaskClientError.remote(message: message)) {
            try await LinearClient(token: "test-token", transport: transport).moveToStarted(identifier: "ABC-1", stateName: "Working")
        }
        #expect(transport.requests.count == 1)
    }

    @Test func moveToStartedFailsWithoutAStartedState() async {
        let states = #"{"data":{"issue":{"id":"i","team":{"states":{"nodes":[{"id":"a","name":"Todo","type":"unstarted","position":1}]}}}}}"#
        let transport = FakeLinearTransport([ok(states)])
        await #expect(throws: TaskClientError.remote(message: "The team has no started state.")) {
            try await LinearClient(token: "test-token", transport: transport).moveToStarted(identifier: "ABC-1")
        }
        #expect(transport.requests.count == 1)
    }

    @Test func identifierWithQuotesStaysInVariables() async throws {
        let transport = FakeLinearTransport([ok(#"{"data":{"issue":null}}"#)])
        let hostile = "ABC-1\") { id } } mutation { x"
        _ = try? await LinearClient(token: "test-token", transport: transport).moveToStarted(identifier: hostile)
        let sent = try body(of: try #require(transport.requests.first))
        #expect(!(try #require(sent["query"] as? String)).contains("mutation { x"))
        #expect((sent["variables"] as? [String: Any])?["id"] as? String == hostile)
    }
}
