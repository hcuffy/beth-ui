import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class RecordingLinearTransport: TaskHttpTransport, Sendable {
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

struct LinearNotificationsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ok(_ json: String) -> TaskHttpResponse {
        TaskHttpResponse(status: 200, body: Data(json.utf8))
    }

    private let issuesJson = """
        {"data":{"viewer":{"assignedIssues":{"nodes":[
        {"identifier":"ABC-12","title":"Add export","url":"https://linear.app/example/issue/ABC-12","description":null,
         "updatedAt":"2026-03-01T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},
         "labels":{"nodes":[]},"team":{"key":"ABC","name":"Example Team"}},
        {"identifier":"ABC-13","title":"Other","url":"https://linear.app/example/issue/ABC-13","description":null,
         "updatedAt":"2026-03-02T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},
         "labels":{"nodes":[]},"team":{"key":"ABC","name":"Example Team"}}]}}}}
        """

    private let notificationsJson = """
        {"data":{"notifications":{"nodes":[
        {"id":"n1","type":"issueAssignedToYou","readAt":null,"archivedAt":null,"snoozedUntilAt":null,
         "createdAt":"2026-03-03T09:00:00.000Z","actor":{"displayName":"Example\\nActor"},"issue":{"identifier":"ABC-12"},"comment":null},
        {"id":"n2","type":"issueNewComment","readAt":null,"archivedAt":null,"snoozedUntilAt":null,
         "createdAt":"2026-03-04T09:00:00.000Z","actor":{"displayName":"Other Actor"},"issue":{"identifier":"ABC-12"},"comment":{"id":"c1"}},
        {"id":"n3","type":"issueStatusChanged","readAt":null,"archivedAt":null,"snoozedUntilAt":null,
         "createdAt":"2026-03-05T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-13"},"comment":null},
        {"id":"n4","type":"issueNewComment","readAt":"2026-03-05T10:00:00.000Z","archivedAt":null,"snoozedUntilAt":null,
         "createdAt":"2026-03-05T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-13"},"comment":{"id":"c2"}},
        {"id":"n5","type":"issueNewComment","readAt":null,"archivedAt":"2026-03-05T10:00:00.000Z","snoozedUntilAt":null,
         "createdAt":"2026-03-05T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-13"},"comment":{"id":"c3"}},
        {"id":"n6","type":"issueNewComment","readAt":null,"archivedAt":null,"snoozedUntilAt":"2999-01-01T00:00:00.000Z",
         "createdAt":"2026-03-05T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-13"},"comment":{"id":"c4"}},
        {"id":"n7","type":"issueNewComment","readAt":null,"archivedAt":null,"snoozedUntilAt":"2026-03-05T10:00:00.000Z",
         "createdAt":"2026-03-05T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-14"},"comment":{"id":"c5"}},
        {},
        {"id":"n8","type":"issueNewComment","readAt":null,"archivedAt":null,"snoozedUntilAt":null,"createdAt":"2026-03-05T09:00:00.000Z"}
        ]}}}
        """

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func parsed() throws -> [LinearNotification] {
        let data = try JSONDecoder().decode(LinearEnvelope<LinearNotificationsData>.self, from: Data(notificationsJson.utf8))
        let nodes = try #require(data.data?.notifications.nodes)
        return LinearNotificationParser.unread(from: nodes, now: now)
    }

    @Test func reasonMapsTypeStringsAsData() {
        #expect(LinearUnreadReason(type: "issueAssignedToYou") == .newlyAssigned)
        #expect(LinearUnreadReason(type: "issueNewComment") == .newComment)
        #expect(LinearUnreadReason(type: "issueMention") == .newComment)
        #expect(LinearUnreadReason(type: "issueCommentMention") == .newComment)
        #expect(LinearUnreadReason(type: "somethingComment") == .newComment)
        #expect(LinearUnreadReason(type: "issueStatusChanged") == .updated)
        #expect(LinearUnreadReason(type: "") == .updated)
    }

    @Test func parserDropsReadArchivedFutureSnoozedAndIncompleteNodes() throws {
        let ids = try parsed().map(\.id)
        #expect(ids == ["n1", "n2", "n3", "n7"])
    }

    @Test func attentionGroupsByIssueAndIgnoresUpdatedReasons() throws {
        let attention = LinearNotificationParser.attention(from: try parsed())
        #expect(Set(attention.keys) == ["ABC-12", "ABC-14"])
        let first = try #require(attention["ABC-12"])
        #expect(first.reasons == [.newlyAssigned, .newComment])
        #expect(first.notificationIds == ["n2", "n1"])
        #expect(first.commentNotificationIds == ["n2"])
        #expect(first.actorName == "Other Actor")
        #expect(first.latestDate == TMetricTimerParser.parseDate("2026-03-04T09:00:00.000Z"))
    }

    @Test func actorNameIsSanitizedToOneLine() throws {
        let notification = LinearNotification(
            id: "n1", identifier: "ABC-1", reason: .newlyAssigned, createdAt: now, actorName: "Example\nActor\u{1B}[0m")
        #expect(LinearNotificationParser.attention(from: [notification])["ABC-1"]?.actorName == "Example Actor[0m")
    }

    @Test func assignedItemsMergeAttentionByIdentifier() async throws {
        let transport = RecordingLinearTransport([ok(issuesJson), ok(notificationsJson)])
        let client = LinearClient(token: "test-token", transport: transport, now: { now })
        let items = try await client.assignedItems()
        #expect(items[0].attention?.reasons == [.newlyAssigned, .newComment])
        #expect(items[0].attention?.actorName == "Other Actor")
        #expect(items[1].attention == nil)
        let sent = try jsonBody(transport.requests[1])
        let query = try #require(sent["query"] as? String)
        #expect(query.contains("... on IssueNotification"))
        #expect(query.contains("$first"))
        #expect((sent["variables"] as? [String: Any])?["first"] as? Int == 100)
    }

    @Test func itemsStillLoadWhenTheNotificationsQueryFails() async throws {
        let failing = RecordingLinearTransport([ok(issuesJson), ok(#"{"errors":[{"message":"boom"}]}"#)])
        let items = try await LinearClient(token: "test-token", transport: failing, now: { now }).assignedItems()
        #expect(items.count == 2)
        #expect(items.allSatisfy { $0.attention == nil })
        let garbage = RecordingLinearTransport([ok(issuesJson), ok("not json")])
        #expect(try await LinearClient(token: "test-token", transport: garbage).assignedItems().count == 2)
    }

    private func attentive(ids: [String]) -> WorkItem {
        var item = WorkItem(source: .linear, kind: .issue, identifier: "ABC-12", title: "T", url: URL(fileURLWithPath: "/"))
        item.attention = WorkItemAttention(reasons: [.newComment], latestDate: now, notificationIds: ids)
        return item
    }

    @Test func markReadSendsIssueInputAndReadAt() async throws {
        let transport = RecordingLinearTransport([ok(#"{"data":{"notificationMarkReadAll":{"success":true}}}"#)])
        try await LinearClient(token: "test-token", transport: transport, now: { now }).markNotificationsRead(for: attentive(ids: ["n1"]))
        #expect(transport.requests.count == 1)
        let sent = try jsonBody(transport.requests[0])
        #expect((sent["query"] as? String)?.contains("notificationMarkReadAll") == true)
        let variables = try #require(sent["variables"] as? [String: Any])
        #expect((variables["input"] as? [String: String]) == ["issueId": "ABC-12"])
        #expect((variables["readAt"] as? String)?.hasPrefix("2027-01-15T") == true)
    }

    @Test func markReadFallsBackToPerNotificationUpdates() async throws {
        let update = ok(#"{"data":{"notificationUpdate":{"success":true}}}"#)
        let transport = RecordingLinearTransport([ok(#"{"errors":[{"message":"bad input"}]}"#), update, update])
        try await LinearClient(token: "test-token", transport: transport, now: { now }).markNotificationsRead(for: attentive(ids: ["n1", "n2"]))
        #expect(transport.requests.count == 3)
        let sent = try jsonBody(transport.requests[2])
        let variables = try #require(sent["variables"] as? [String: Any])
        #expect(variables["id"] as? String == "n2")
        let input = try #require(variables["input"] as? [String: String])
        #expect(input["readAt"]?.hasPrefix("2027-01-15T") == true)
    }

    @Test func markReadThrowsWhenNothingWorks() async {
        let transport = RecordingLinearTransport([ok(#"{"errors":[{"message":"bad input"}]}"#)])
        let client = LinearClient(token: "test-token", transport: transport, now: { now })
        await #expect(throws: TaskClientError.self) { try await client.markNotificationsRead(for: attentive(ids: [])) }
    }
}
