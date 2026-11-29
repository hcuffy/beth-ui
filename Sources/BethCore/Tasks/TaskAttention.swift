import Foundation

public enum WorkItemAttentionReason: String, CaseIterable, Codable, Comparable, Sendable {
    case newlyAssigned
    case newComment

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }

    private var sortOrder: Int { self == .newlyAssigned ? 0 : 1 }

    public var badgeTitle: String {
        switch self {
        case .newlyAssigned: "New"
        case .newComment: "New comment"
        }
    }

    public var symbolName: String {
        switch self {
        case .newlyAssigned: "sparkle"
        case .newComment: "bubble.left.fill"
        }
    }
}

public struct WorkItemAttention: Equatable, Hashable, Codable, Sendable {
    private static let actorLimit = 80

    public var reasons: Set<WorkItemAttentionReason>
    public var latestDate: Date
    public var notificationIds: [String]
    public var commentNotificationIds: [String]
    public var actorName: String?

    public init(reasons: Set<WorkItemAttentionReason>, latestDate: Date, notificationIds: [String]) {
        self.reasons = reasons
        self.latestDate = latestDate
        self.notificationIds = notificationIds
        self.commentNotificationIds = []
        self.actorName = nil
    }

    public static func sanitizedActor(_ name: String?) -> String? {
        guard let name else { return nil }
        let cleaned = String(ControlCharacterSanitizer.singleLine(name).prefix(actorLimit))
        return cleaned.isEmpty ? nil : cleaned
    }

    public var orderedReasons: [WorkItemAttentionReason] { reasons.sorted() }
}

public protocol TaskNotificationClient: TaskClient {
    func markNotificationsRead(for item: WorkItem) async throws(TaskClientError)
}

public enum TaskAttentionText {
    public static func accessibilityLabel(for reason: WorkItemAttentionReason, actor: String?) -> String {
        let base = reason == .newlyAssigned ? "Newly assigned to you" : "New comment you have not read"
        guard let actor = WorkItemAttention.sanitizedActor(actor) else { return base }
        return "\(base), from \(actor)"
    }

    public static func tooltip(for reason: WorkItemAttentionReason, actor: String?) -> String {
        guard let actor = WorkItemAttention.sanitizedActor(actor) else { return reason.badgeTitle }
        return "\(reason.badgeTitle) from \(actor)"
    }

    public static func newCommentBody(for item: WorkItem) -> String {
        let identifier = ControlCharacterSanitizer.singleLine(item.identifier)
        guard let actor = WorkItemAttention.sanitizedActor(item.attention?.actorName) else { return "\(identifier): new comment" }
        return "\(identifier): new comment from \(actor)"
    }
}
