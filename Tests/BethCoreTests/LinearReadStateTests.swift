import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct LinearReadStateTests {
    private let issues = """
        {"data":{"viewer":{"assignedIssues":{"nodes":[
        {"identifier":"ABC-12","title":"Add export","url":"https://linear.app/example/issue/ABC-12","description":null,
         "updatedAt":"2026-03-01T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},
         "labels":{"nodes":[]},"team":{"key":"ABC","name":"Example Team"}}]}}}}
        """

    private let unread = """
        {"data":{"notifications":{"nodes":[
        {"id":"n1","type":"issueNewComment","readAt":null,"archivedAt":null,"snoozedUntilAt":null,
         "createdAt":"2026-03-04T09:00:00.000Z","actor":{"displayName":"Other Actor"},"issue":{"identifier":"ABC-12"},"comment":{"id":"c1"}}
        ]}}}
        """

    private let allRead = #"{"data":{"notifications":{"nodes":[]}}}"#

    private func transport(notifications: @escaping @Sendable () -> TaskHttpResponse) -> RecordingTaskTransport {
        let issuesBody = issues
        return RecordingTaskTransport { request in
            let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            if body.contains("assignedIssues") { return TaskHttpResponse(status: 200, body: Data(issuesBody.utf8)) }
            return notifications()
        }
    }

    private func respond(_ text: String, status: Int = 200) -> TaskHttpResponse {
        TaskHttpResponse(status: status, body: Data(text.utf8))
    }

    private func entries(_ store: TasksStore) -> [InboxEntry] {
        let unread = Set(store.items.filter(store.needsAttention).map(\.id))
        let sources = InboxSources(agents: [], workItems: store.items, slackItems: [], unreadAttentionIds: unread)
        return InboxBuilder.entries(sources)
    }

    @Test func aNotificationReadInLinearClearsTheInboxOnTheNextSync() async {
        let state = Mutex(unread)
        let linear = transport { TaskHttpResponse(status: 200, body: Data(state.withLock { $0 }.utf8)) }
        let client = LinearClient(token: "test-token", transport: linear)
        let store = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .linear ? client : nil }))
        await store.refresh()
        #expect(entries(store).map(\.reason) == [.newComment])
        state.withLock { $0 = allRead }
        await store.refresh()
        #expect(entries(store).isEmpty)
    }

    @Test func aFailedUnreadQueryIsFlaggedAndKeepsTheEntry() async {
        let state = Mutex(unread)
        let linear = transport { TaskHttpResponse(status: 200, body: Data(state.withLock { $0 }.utf8)) }
        let client = LinearClient(token: "test-token", transport: linear)
        let store = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .linear ? client : nil }))
        await store.refresh()
        state.withLock { $0 = #"{"errors":[{"message":"server error"}]}"# }
        let failing = try? await client.fetchAssigned()
        #expect(failing?.notificationsFailed == true)
        await store.refresh()
        #expect(entries(store).map(\.reason) == [.newComment])
    }

    @Test func aWorkingUnreadQueryIsNotFlagged() async throws {
        let linear = transport { TaskHttpResponse(status: 200, body: Data(allRead.utf8)) }
        let result = try await LinearClient(token: "test-token", transport: linear).fetchAssigned()
        #expect(!result.notificationsFailed)
    }
}
