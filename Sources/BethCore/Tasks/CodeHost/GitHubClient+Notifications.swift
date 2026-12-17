import Foundation

struct GitHubNotificationNotes {
    var notes: [TaskNote]
    var didFail: Bool
}

extension GitHubClient: TaskNotificationClient {
    static let threadPrefix = "github-thread:"

    func notificationNotes() async -> GitHubNotificationNotes {
        guard let data = try? await requester.get("/notifications?per_page=50"),
            let notifications = try? CodeHostJson.decode([GitHubNotification].self, from: data)
        else { return GitHubNotificationNotes(notes: [], didFail: true) }
        let closed = await closedNotificationIds(in: notifications)
        return GitHubNotificationNotes(notes: notifications.filter { !closed.contains($0.id) }.compactMap { $0.note() }, didFail: false)
    }

    public func markNotificationsRead(for item: WorkItem) async throws(TaskClientError) {
        var firstError: TaskClientError?
        for threadId in (item.attention?.notificationIds ?? []).compactMap(Self.threadId) {
            do {
                _ = try await requester.perform(CodeHostRequest(method: "PATCH", target: "/notifications/threads/\(threadId)", body: nil))
            } catch {
                if error.stopsFurtherRequests { throw error }
                firstError = firstError ?? error
            }
        }
        if let firstError { throw firstError }
    }

    private static func threadId(from notificationId: String) -> String? {
        guard notificationId.hasPrefix(threadPrefix) else { return nil }
        let value = notificationId.dropFirst(threadPrefix.count)
        guard !value.isEmpty, value.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return String(value)
    }

    private func closedNotificationIds(in notifications: [GitHubNotification]) async -> Set<String> {
        let subjects = notifications.compactMap { notification in
            notification.subjectReference.map { (notification.id, $0) }
        }.prefix(GitHubSubjectStateQuery.maximumSubjects)
        guard !subjects.isEmpty else { return [] }
        do {
            let body = try GitHubSubjectStateQuery.body(for: subjects.map(\.1))
            let answer = try await graphQlRequester.perform(CodeHostRequest(method: "POST", target: "/graphql", body: body))
            let closedIndexes = try GitHubSubjectStateQuery.closedIndexes(from: answer)
            return Set(subjects.enumerated().filter { closedIndexes.contains($0.offset) }.map(\.element.0))
        } catch {
            return []
        }
    }
}
