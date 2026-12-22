import Foundation

struct GitHubNotificationNotes {
    var notes: [TaskNote]
    var didFail: Bool
}

extension GitHubClient: TaskNotificationClient {
    static let threadPrefix = "github-thread:"

    func notificationNotes() async -> GitHubNotificationNotes {
        guard let participating = await notifications(at: "/notifications?participating=true&per_page=50"),
            let general = await notifications(at: "/notifications?per_page=50")
        else { return GitHubNotificationNotes(notes: [], didFail: true) }
        let participatingIds = Set(participating.map(\.id))
        let notifications = participating + general.filter { !participatingIds.contains($0.id) }
        let closed = await closedNotificationIds(in: notifications)
        return GitHubNotificationNotes(notes: notifications.filter { !closed.contains($0.id) }.compactMap { $0.note() }, didFail: false)
    }

    private func notifications(at target: String) async -> [GitHubNotification]? {
        guard let data = try? await requester.get(target) else { return nil }
        return try? CodeHostJson.decode([GitHubNotification].self, from: data)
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
        }
        var closed = Set<String>()
        for start in stride(from: 0, to: subjects.count, by: GitHubSubjectStateQuery.maximumSubjects) {
            let end = min(start + GitHubSubjectStateQuery.maximumSubjects, subjects.count)
            closed.formUnion(await closedIds(among: Array(subjects[start..<end])))
        }
        return closed
    }

    private func closedIds(among subjects: [(String, GitHubSubjectReference)]) async -> Set<String> {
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
