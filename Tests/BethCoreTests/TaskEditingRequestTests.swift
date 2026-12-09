import Foundation
import Testing

@testable import BethCore

struct TaskEditingRequestTests {
    private func item(_ source: TaskSource, kind: WorkItemKind = .issue, identifier: String = "#12") throws -> WorkItem {
        let url = try #require(URL(string: "https://example.com/item"))
        var item = WorkItem(source: source, kind: kind, identifier: identifier, title: "Title", url: url)
        item.projectPath = "example/app"
        return item
    }

    private func sent(_ transport: RecordingTaskTransport) -> [String] {
        transport.recorded.map {
            "\($0.httpMethod ?? "") \($0.url?.absoluteString ?? "") \(String(decoding: $0.httpBody ?? Data(), as: UTF8.self))"
        }
    }

    @Test func gitHubWritesGoToTheIssue() async throws {
        let transport = RecordingTaskTransport { _ in jsonResponse("{}", status: 201) }
        let client = try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "test-token", transport: transport))
        try await client.addComment("Hello", to: try item(.github))
        try await client.setStatus(TaskStatusOption(id: "closed", title: "Close"), of: try item(.github, kind: .changeRequest))
        #expect(
            sent(transport) == [
                #"POST https://api.github.com/repos/example/app/issues/12/comments {"body":"Hello"}"#,
                #"PATCH https://api.github.com/repos/example/app/issues/12 {"state":"closed"}"#,
            ])
    }

    @Test func gitLabWritesGoToTheMergeRequest() async throws {
        let transport = RecordingTaskTransport { _ in jsonResponse("{}") }
        let client = try GitLabClient(configuration: CodeHostConfiguration(baseUrl: "https://gitlab.com", token: "test-token", transport: transport))
        try await client.updateDescription("New", of: try item(.gitlab, kind: .changeRequest, identifier: "!7"))
        #expect(sent(transport) == [#"PUT https://gitlab.com/api/v4/projects/example%2Fapp/merge_requests/7 {"description":"New"}"#])
    }

    @Test func linearDetailsListOtherStatesAndKeepTheFullDescription() async throws {
        let long = String(repeating: "a ", count: 5000)
        let transport = RecordingTaskTransport { _ in
            jsonResponse(
                """
                {"data": {"issue": {"id": "uuid", "description": "\(long)", "state": {"id": "s1", "name": "Todo"},
                  "comments": {"nodes": [{"id": "c1", "body": "Hi", "createdAt": "2026-01-02T03:04:05.000Z", "user": null}]},
                  "team": {"states": {"nodes": [
                    {"id": "s2", "name": "Done", "type": "completed", "position": 2},
                    {"id": "s1", "name": "Todo", "type": "unstarted", "position": 1}]}}}}}
                """)
        }
        let details = try await LinearClient(token: "test-token", transport: transport).details(for: try item(.linear, identifier: "ENG-1"))
        #expect(details.description == long)
        #expect(details.statusOptions.map(\.title) == ["Done"])
        #expect(details.comments.map(\.author) == ["Integration"])
    }
}
