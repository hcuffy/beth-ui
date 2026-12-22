import Foundation

struct LinearNotificationsData: Decodable {
    struct Connection: Decodable {
        var nodes: [LinearNotificationNode]
        var pageInfo: LinearIssuesData.PageInfo?

        var nextCursor: String? {
            guard pageInfo?.hasNextPage == true, let cursor = pageInfo?.endCursor, !cursor.isEmpty else { return nil }
            return cursor
        }
    }

    var notifications: Connection
}

struct LinearNotificationNode: Decodable {
    struct Actor: Decodable {
        var displayName: String?
    }

    struct Issue: Decodable {
        var identifier: String?
    }

    struct Comment: Decodable {
        var id: String?
    }

    var id: String?
    var type: String?
    var readAt: String?
    var archivedAt: String?
    var snoozedUntilAt: String?
    var createdAt: String?
    var actor: Actor?
    var issue: Issue?
    var comment: Comment?
}

struct LinearMarkReadAllData: Decodable {
    struct Result: Decodable {
        var success: Bool
    }

    var notificationMarkReadAll: Result
}

struct LinearNotificationUpdateData: Decodable {
    struct Result: Decodable {
        var success: Bool
    }

    var notificationUpdate: Result
}

enum LinearUnreadReason: Equatable, Sendable {
    case newlyAssigned
    case newComment
    case updated

    private static let commentTypes: Set<String> = ["issueMention", "issueCommentMention", "issueNewComment"]

    init(type: String) {
        if type == "issueAssignedToYou" {
            self = .newlyAssigned
        } else if type.localizedCaseInsensitiveContains("comment") || Self.commentTypes.contains(type) {
            self = .newComment
        } else {
            self = .updated
        }
    }
}

struct LinearNotification: Equatable, Sendable {
    var id: String
    var identifier: String
    var reason: LinearUnreadReason
    var createdAt: Date
    var actorName: String?
}

enum LinearNotificationParser {
    static func unread(from nodes: [LinearNotificationNode], now: Date) -> [LinearNotification] {
        nodes.compactMap { node in
            guard let id = node.id, !id.isEmpty, let identifier = node.issue?.identifier, !identifier.isEmpty else { return nil }
            guard node.readAt == nil, node.archivedAt == nil else { return nil }
            if let snoozed = node.snoozedUntilAt {
                guard let until = TMetricTimerParser.parseDate(snoozed), until <= now else { return nil }
            }
            let created = node.createdAt.flatMap(TMetricTimerParser.parseDate) ?? .distantPast
            return LinearNotification(
                id: id, identifier: identifier, reason: LinearUnreadReason(type: node.type ?? ""), createdAt: created,
                actorName: node.actor?.displayName)
        }
    }

    static func attention(from notifications: [LinearNotification]) -> [String: WorkItemAttention] {
        var result: [String: WorkItemAttention] = [:]
        let highlighted = notifications.filter { $0.reason != .updated }.sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }
        for notification in highlighted {
            let reason: WorkItemAttentionReason = notification.reason == .newlyAssigned ? .newlyAssigned : .newComment
            if var existing = result[notification.identifier] {
                existing.reasons.insert(reason)
                existing.notificationIds.append(notification.id)
                if reason == .newComment { existing.commentNotificationIds.append(notification.id) }
                result[notification.identifier] = existing
                continue
            }
            var attention = WorkItemAttention(reasons: [reason], latestDate: notification.createdAt, notificationIds: [notification.id])
            attention.actorName = WorkItemAttention.sanitizedActor(notification.actorName)
            if reason == .newComment { attention.commentNotificationIds = [notification.id] }
            result[notification.identifier] = attention
        }
        return result
    }
}
