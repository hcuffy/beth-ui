import Foundation

extension LinearClient {
    static let notificationLimit = 100

    func unreadAttention() async throws(TaskClientError) -> [String: WorkItemAttention] {
        let data: LinearNotificationsData = try await execute(
            query: LinearQueries.unreadNotifications, variables: ["first": Self.notificationLimit])
        let unread = LinearNotificationParser.unread(from: data.notifications.nodes, now: now())
        return LinearNotificationParser.attention(from: unread)
    }

    public func markNotificationsRead(for item: WorkItem) async throws(TaskClientError) {
        let readAt = Self.timestamp(now())
        do {
            let variables: [String: Any] = ["input": ["issueId": item.identifier], "readAt": readAt]
            let result: LinearMarkReadAllData = try await execute(query: LinearQueries.markIssueNotificationsRead, variables: variables)
            if result.notificationMarkReadAll.success { return }
        } catch {
            if item.attention?.notificationIds.isEmpty ?? true { throw error }
        }
        let ids = item.attention?.notificationIds ?? []
        guard !ids.isEmpty else { throw .remote(message: "Linear did not mark the notifications as read.") }
        for id in ids {
            let variables: [String: Any] = ["id": id, "input": ["readAt": readAt]]
            let result: LinearNotificationUpdateData = try await execute(query: LinearQueries.markNotificationRead, variables: variables)
            guard result.notificationUpdate.success else { throw .remote(message: "Linear did not mark the notification as read.") }
        }
    }

    static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}
