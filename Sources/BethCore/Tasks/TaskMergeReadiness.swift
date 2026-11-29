import Foundation

extension WorkItem {
    public var isWaitingForMyMerge: Bool {
        guard source == .github, kind == .changeRequest, !isDraft else { return false }
        guard state != "closed", state != "merged" else { return false }
        return review?.decision == .approved && checkStatus == .passed
    }
}

public enum TaskScope: String, CaseIterable, Identifiable, Sendable {
    case all
    case waitingForMerge

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All"
        case .waitingForMerge: "Waiting for my merge"
        }
    }

    public var emptyTitle: String {
        switch self {
        case .all: "No tasks"
        case .waitingForMerge: "Nothing is waiting for your merge"
        }
    }

    public var emptyDescription: String {
        switch self {
        case .all: ""
        case .waitingForMerge: "Your GitHub pull requests show up here once they are approved and their checks are green. Beth never merges for you."
        }
    }

    public func apply(to items: [WorkItem]) -> [WorkItem] {
        switch self {
        case .all: items
        case .waitingForMerge: items.filter(\.isWaitingForMyMerge).sorted { $0.updatedAt > $1.updatedAt }
        }
    }
}

public struct TaskListCounts: Equatable, Sendable {
    public var reviewRequests: Int
    public var assignedIssues: Int
    public var waitingForMerge: Int

    public init(_ items: [WorkItem]) {
        reviewRequests = items.filter { $0.kind == .reviewRequest }.count
        assignedIssues = items.filter { $0.kind == .issue }.count
        waitingForMerge = items.filter(\.isWaitingForMyMerge).count
    }

    public var isEmpty: Bool { reviewRequests == 0 && assignedIssues == 0 && waitingForMerge == 0 }
}
