import Foundation
import Testing

@testable import BethCore

struct GitHubPartialListTests {
    private static let emptyPullRequests = #"{"data":{"assigned":{"nodes":[]},"reviews":{"nodes":[]}}}"#
    private static let allClosed = (0..<50).map { #""s\#($0)":{"issueOrPullRequest":{"state":"CLOSED"}}"# }.joined(separator: ",")

    private func makeClient(_ transport: RecordingTaskTransport) throws -> GitHubClient {
        try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "test-token", transport: transport))
    }

    private static func bodyText(_ request: URLRequest) -> String {
        request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private static func notification(id: Int, reason: String) -> String {
        """
        {"id":"\(id)","reason":"\(reason)","updated_at":"2026-02-03T04:05:06Z",
         "subject":{"title":"Thread \(id)","url":"https://api.github.com/repos/example/app/issues/\(id)","type":"Issue"},
         "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}}
        """
    }

    private static func list(_ rows: [String]) -> String { "[" + rows.joined(separator: ",") + "]" }

    private func router(participating: [String], general: [String], states: String = #"{"data":{}}"#) -> RecordingTaskTransport {
        RecordingTaskTransport { request in
            let url = request.url?.absoluteString ?? ""
            if url.hasSuffix("/graphql") {
                return jsonResponse(Self.bodyText(request).contains("issueOrPullRequest") ? states : Self.emptyPullRequests)
            }
            if url.contains("/notifications") { return jsonResponse(Self.list(url.contains("participating=true") ? participating : general)) }
            return jsonResponse("[]")
        }
    }

    @Test func aMissingReviewListIsAFailureNotAnEmptyList() async throws {
        let transport = RecordingTaskTransport { request in
            if request.url?.path == "/graphql" { return jsonResponse(#"{"data":{"assigned":{"nodes":[]},"reviews":null}}"#) }
            return jsonResponse("[]")
        }
        await #expect(throws: TaskClientError.remote(message: "GitHub returned only part of the pull request list.")) {
            try await makeClient(transport).fetchAssigned()
        }
    }

    @Test func aMentionBehindFiftySubscribedNotificationsStillShows() async throws {
        let subscribed = (1...50).map { Self.notification(id: $0, reason: "subscribed") }
        let mention = Self.notification(id: 99, reason: "mention")
        let transport = router(participating: [mention], general: subscribed)
        let items = try await makeClient(transport).assignedItems().filter { $0.kind == .notification }
        #expect(items.contains { $0.identifier == "#99" })
        #expect(items.count == 51)
    }

    @Test func everySubjectIsCheckedForClosedStateNotOnlyTheFirstFifty() async throws {
        let issues = (1...60).map { Self.notification(id: $0, reason: "subscribed") }
        let transport = router(participating: [], general: issues, states: #"{"data":{\#(Self.allClosed)}}"#)
        let items = try await makeClient(transport).assignedItems().filter { $0.kind == .notification }
        #expect(items.isEmpty)
        #expect(transport.recorded.filter { Self.bodyText($0).contains("issueOrPullRequest") }.count == 2)
    }
}
