import Foundation

public struct ConversationFocus: Sendable, Equatable {
    public var isExpanded = false
    public private(set) var pendingTarget: Int?

    public init() {}

    public mutating func open(messageIndex: Int?) {
        guard let messageIndex else { return }
        isExpanded = true
        pendingTarget = messageIndex
    }

    public func target(messageCount: Int) -> Int? {
        guard isExpanded, let pendingTarget, (0..<messageCount).contains(pendingTarget) else { return nil }
        return pendingTarget
    }

    public mutating func didScroll() {
        pendingTarget = nil
    }
}
