import Foundation

struct TaskNote: Equatable, Sendable {
    var id: String
    var projectPath: String?
    var identifier: String
    var reason: WorkItemAttentionReason?
    var date: Date
    var actorName: String?
    var standalone: WorkItem?
}

enum TaskNoteMerger {
    static func merge(_ notes: [TaskNote], into items: [WorkItem]) -> [WorkItem] {
        var merged = items
        var standalones: [WorkItem] = []
        for note in notes.sorted(by: { ($0.date, $0.id) < ($1.date, $1.id) }) {
            let matchingIndices = merged.indices.filter { matches(merged[$0], note) }
            if !matchingIndices.isEmpty {
                guard let reason = note.reason else { continue }
                for index in matchingIndices { merged[index].attention = adding(note, reason: reason, to: merged[index].attention) }
                continue
            }
            guard let standalone = note.standalone else { continue }
            if let index = standalones.firstIndex(where: { $0.id == standalone.id }) {
                standalones[index].attention = adding(note, reason: note.reason, to: standalones[index].attention)
            } else {
                var item = standalone
                item.attention = adding(note, reason: note.reason, to: nil)
                standalones.append(item)
            }
        }
        return merged + standalones
    }

    private static func matches(_ item: WorkItem, _ note: TaskNote) -> Bool {
        item.kind != .notification && item.projectPath == note.projectPath && item.identifier == note.identifier
    }

    private static func adding(_ note: TaskNote, reason: WorkItemAttentionReason?, to existing: WorkItemAttention?) -> WorkItemAttention {
        var attention = existing ?? WorkItemAttention(reasons: [], latestDate: note.date, notificationIds: [])
        if let reason { attention.reasons.insert(reason) }
        attention.notificationIds.append(note.id)
        if reason == .newComment { attention.commentNotificationIds.append(note.id) }
        if existing == nil || note.date >= attention.latestDate {
            attention.latestDate = note.date
            attention.actorName = WorkItemAttention.sanitizedActor(note.actorName) ?? attention.actorName
        }
        return attention
    }
}
