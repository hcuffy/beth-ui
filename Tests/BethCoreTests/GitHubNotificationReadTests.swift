import BethCore
import Foundation
import Synchronization
import Testing

struct GitHubNotificationReadTests {
    private static func bodyText(_ request: URLRequest) -> String {
        request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    fileprivate func makeClient(_ transport: RecordingTaskTransport) throws -> GitHubClient {
        try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "test-token", transport: transport))
    }

    private func notification(id: String, number: Int, type: String = "Issue", path: String = "issues") -> String {
        """
        {"id":"\(id)","reason":"subscribed","updated_at":"2026-02-03T04:05:0\(id)Z",
         "subject":{"title":"Thread \(number)","url":"https://api.github.com/repos/example/app/\(path)/\(number)","type":"\(type)"},
         "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}}
        """
    }

    private func transport(notifications: [String], states: String?) -> RecordingTaskTransport {
        let list = "[" + notifications.joined(separator: ",") + "]"
        return RecordingTaskTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.hasSuffix("/graphql"), Self.bodyText(request).contains("issueOrPullRequest") {
                guard let states else { return jsonResponse("{}", status: 502) }
                return jsonResponse(states)
            }
            if path.hasSuffix("/graphql") { return jsonResponse(#"{"data":{"assigned":{"nodes":[]},"reviews":{"nodes":[]}}}"#) }
            if path.contains("/notifications") { return jsonResponse(list) }
            return jsonResponse("[]")
        }
    }

    private func standalone(_ transport: RecordingTaskTransport) async throws -> [WorkItem] {
        try await makeClient(transport).assignedItems().filter { $0.kind == .notification }
    }

    @Test func closedAndMergedSubjectsAreDropped() async throws {
        let states = """
            {"data":{"s0":{"issueOrPullRequest":{"state":"CLOSED"}},"s1":{"issueOrPullRequest":{"state":"MERGED"}},
            "s2":{"issueOrPullRequest":{"state":"OPEN"}}}}
            """
        let router = transport(
            notifications: [
                notification(id: "1", number: 10), notification(id: "2", number: 11, type: "PullRequest", path: "pulls"),
                notification(id: "3", number: 12),
            ], states: states)
        let items = try await standalone(router)
        #expect(items.map(\.identifier) == ["#12"])
    }

    @Test func theStateQueryCarriesNamesAsVariablesNotAsQueryText() async throws {
        let router = transport(notifications: [notification(id: "1", number: 10)], states: #"{"data":{"s0":null}}"#)
        _ = try await standalone(router)
        let call = try #require(router.recorded.first { Self.bodyText($0).contains("issueOrPullRequest") })
        let sent = Self.bodyText(call)
        #expect(sent.contains("\"owner0\":\"example\""))
        #expect(sent.contains("\"number0\":10"))
        #expect(!sent.contains("repository(owner: \\\"example\\\""))
    }

    @Test func aFailedStateQueryKeepsTheNotifications() async throws {
        let router = transport(notifications: [notification(id: "1", number: 10), notification(id: "2", number: 11)], states: nil)
        #expect(try await standalone(router).count == 2)
    }

    @Test func anUnknownSubjectKeepsTheNotification() async throws {
        let router = transport(notifications: [notification(id: "1", number: 10)], states: #"{"data":{"s0":null}}"#)
        #expect(try await standalone(router).count == 1)
    }

    @Test func notificationsWithoutAnIssueOrPullRequestNeverTriggerAStateQuery() async throws {
        let ciNotification = notification(id: "1", number: 55, type: "CheckSuite", path: "check-suites")
        let router = transport(notifications: [ciNotification], states: nil)
        #expect(try await standalone(router).count == 1)
        #expect(!router.recorded.contains { Self.bodyText($0).contains("issueOrPullRequest") })
    }

    private func notificationItem(ids: [String]) -> WorkItem {
        var item = WorkItem(
            source: .github, kind: .notification, identifier: "#10", title: "Thread",
            url: URL(string: "https://github.com/example/app/issues/10") ?? URL(fileURLWithPath: "/"))
        item.attention = WorkItemAttention(reasons: [.newComment], latestDate: .distantPast, notificationIds: ids)
        return item
    }

    @Test func markReadPatchesEachThread() async throws {
        let router = RecordingTaskTransport { _ in jsonResponse("", status: 205) }
        try await makeClient(router).markNotificationsRead(for: notificationItem(ids: ["github-thread:41", "github-thread:42"]))
        let calls = router.recorded
        #expect(calls.map { $0.httpMethod } == ["PATCH", "PATCH"])
        #expect(
            calls.compactMap { $0.url?.absoluteString } == [
                "https://api.github.com/notifications/threads/41", "https://api.github.com/notifications/threads/42",
            ])
        #expect(calls.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer test-token" })
    }

    @Test func markReadRejectsThreadIdsThatAreNotPlainNumbers() async throws {
        let router = RecordingTaskTransport { _ in jsonResponse("", status: 205) }
        let ids = ["github-thread:../user", "github-thread:", "github-thread:1/2", "linear:7", "github-thread:4a"]
        try await makeClient(router).markNotificationsRead(for: notificationItem(ids: ids))
        #expect(router.recorded.isEmpty)
    }

    @Test func markReadStopsAtTheFirstRefusal() async throws {
        let router = RecordingTaskTransport { request in
            request.url?.lastPathComponent == "41" ? jsonResponse("", status: 403) : jsonResponse("", status: 205)
        }
        await #expect(throws: TaskClientError.forbidden) {
            try await makeClient(router).markNotificationsRead(for: notificationItem(ids: ["github-thread:41", "github-thread:42"]))
        }
        #expect(router.recorded.count == 1)
    }

    @Test func markReadStopsWhenRateLimited() async throws {
        let router = RecordingTaskTransport { _ in jsonResponse("", status: 429) }
        await #expect(throws: TaskClientError.rateLimited) {
            try await makeClient(router).markNotificationsRead(for: notificationItem(ids: ["github-thread:41", "github-thread:42"]))
        }
        #expect(router.recorded.count == 1)
    }

    @Test func markReadReportsAThreadFailureAndStillTriesTheOtherThreads() async throws {
        let router = RecordingTaskTransport { request in
            request.url?.lastPathComponent == "41" ? jsonResponse("", status: 404) : jsonResponse("", status: 205)
        }
        await #expect(throws: TaskClientError.http(status: 404)) {
            try await makeClient(router).markNotificationsRead(for: notificationItem(ids: ["github-thread:41", "github-thread:42"]))
        }
        #expect(router.recorded.count == 2)
    }
}

extension GitHubNotificationReadTests {
    @Test func aFailedNotificationsCallIsFlaggedAndAWorkingOneIsNot() async throws {
        let working = transport(notifications: [notification(id: "1", number: 10)], states: nil)
        #expect(try await makeClient(working).fetchAssigned().notificationsFailed == false)
        let denied = RecordingTaskTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.contains("/notifications") { return jsonResponse(#"{"message":"Forbidden"}"#, status: 403) }
            if path.hasSuffix("/graphql") { return jsonResponse(#"{"data":{"assigned":{"nodes":[]},"reviews":{"nodes":[]}}}"#) }
            return jsonResponse("[]")
        }
        #expect(try await makeClient(denied).fetchAssigned().notificationsFailed == true)
    }

    @Test func aMalformedNotificationsAnswerIsFlagged() async throws {
        let broken = RecordingTaskTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.contains("/notifications") { return jsonResponse("not json") }
            if path.hasSuffix("/graphql") { return jsonResponse(#"{"data":{"assigned":{"nodes":[]},"reviews":{"nodes":[]}}}"#) }
            return jsonResponse("[]")
        }
        #expect(try await makeClient(broken).fetchAssigned().notificationsFailed == true)
    }
}
