import Foundation

public enum InboxStatus: Equatable, Sendable {
    case allClear
    case loading
    case nothingConnected
    case sourcesFailed(count: Int)

    public static func make(taskStates: [TaskSource: TaskSourceState], slackState: SlackState) -> InboxStatus {
        var failed = 0
        var isLoading = false
        var hasConnection = false
        for state in taskStates.values {
            switch state {
            case .notConfigured: break
            case .loading:
                isLoading = true
                hasConnection = true
            case .loaded: hasConnection = true
            case .failed:
                failed += 1
                hasConnection = true
            }
        }
        switch slackState {
        case .notConfigured: break
        case .loading:
            isLoading = true
            hasConnection = true
        case .loaded: hasConnection = true
        case .failed:
            failed += 1
            hasConnection = true
        }
        if failed > 0 { return .sourcesFailed(count: failed) }
        if !hasConnection { return .nothingConnected }
        return isLoading ? .loading : .allClear
    }

    public var failedCount: Int {
        if case .sourcesFailed(let count) = self { count } else { 0 }
    }

    public func noticeLine(isListEmpty: Bool, filter: String) -> String? {
        let isEmptyViewShown = isListEmpty && filter.trimmingCharacters(in: .whitespaces).isEmpty
        return isEmptyViewShown ? nil : failureLine
    }

    public var failureLine: String? {
        guard case .sourcesFailed(let count) = self else { return nil }
        return count == 1 ? "1 source failed to load" : "\(count) sources failed to load"
    }
}
