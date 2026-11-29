import Foundation

public struct WorkItemGroup: Identifiable, Equatable, Sendable {
    public var kind: WorkItemKind
    public var items: [WorkItem]

    public var id: WorkItemKind { kind }
    public var title: String { kind.groupTitle }
}

extension WorkItemKind {
    public var groupTitle: String {
        switch self {
        case .reviewRequest: "Review requests"
        case .issue: "Assigned issues"
        case .changeRequest: "My pull/merge requests"
        case .notification: "GitHub notifications"
        }
    }

    public var singularTitle: String {
        switch self {
        case .reviewRequest: "Review request"
        case .issue: "Issue"
        case .changeRequest: "Pull/merge request"
        case .notification: "Notification"
        }
    }
}

public enum TaskListGrouping {
    public static let kindOrder: [WorkItemKind] = [.reviewRequest, .issue, .changeRequest, .notification]
    public static let menuBarKinds: [WorkItemKind] = [.reviewRequest, .issue]

    public static func groups(_ items: [WorkItem]) -> [WorkItemGroup] {
        kindOrder.compactMap { kind in
            let matching = items.filter { $0.kind == kind }
            return matching.isEmpty ? nil : WorkItemGroup(kind: kind, items: matching)
        }
    }

    public static func orderedItems(_ items: [WorkItem]) -> [WorkItem] {
        groups(items).flatMap(\.items)
    }

    public static func highlightedFirst(_ items: [WorkItem], isHighlighted: (WorkItem) -> Bool) -> [WorkItem] {
        items.filter(isHighlighted) + items.filter { !isHighlighted($0) }
    }

    public static func menuBarItems(_ items: [WorkItem], limit: Int, isHighlighted: (WorkItem) -> Bool = { _ in false }) -> [WorkItem] {
        let candidates = items.filter { menuBarKinds.contains($0.kind) }
        let ordered = groups(candidates.filter(isHighlighted)).flatMap(\.items) + groups(candidates.filter { !isHighlighted($0) }).flatMap(\.items)
        return Array(ordered.prefix(max(0, limit)))
    }

    public static func adjacentId(in items: [WorkItem], from currentId: String?, offset: Int) -> String? {
        let ordered = orderedItems(items)
        guard !ordered.isEmpty else { return nil }
        guard let currentId, let index = ordered.firstIndex(where: { $0.id == currentId }) else {
            return offset >= 0 ? ordered.first?.id : ordered.last?.id
        }
        return ordered[min(max(index + offset, 0), ordered.count - 1)].id
    }
}
