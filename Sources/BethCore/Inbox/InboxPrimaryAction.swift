import Foundation

public enum InboxPrimaryAction: Equatable, Sendable {
    case jump
    case start
    case open

    public var title: String {
        switch self {
        case .jump: "Jump"
        case .start: "Start"
        case .open: "Open"
        }
    }

    public init(_ entry: InboxEntry) {
        switch entry.content {
        case .agent: self = .jump
        case .workItem(let item): self = item.kind == .issue && entry.reason != .newComment ? .start : .open
        case .slack, .localTask, .focusPending: self = .open
        }
    }
}
