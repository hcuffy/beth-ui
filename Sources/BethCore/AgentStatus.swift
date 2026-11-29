import Foundation

public enum AgentStatus: String, CaseIterable, Identifiable, Sendable {
    case working
    case waitingForReply
    case needsPermission
    case doneUnseen
    case idle

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .working: "circle.fill"
        case .waitingForReply: "circle.lefthalf.filled"
        case .needsPermission: "exclamationmark.triangle.fill"
        case .doneUnseen: "checkmark.circle.fill"
        case .idle: "circle"
        }
    }

    public var colorName: String {
        switch self {
        case .working: "blue"
        case .waitingForReply: "orange"
        case .needsPermission: "red"
        case .doneUnseen: "green"
        case .idle: "gray"
        }
    }

    public var accessibilityLabel: String {
        switch self {
        case .working: "Working"
        case .waitingForReply: "Waiting for your reply"
        case .needsPermission: "Needs permission"
        case .doneUnseen: "Done, not yet seen"
        case .idle: "Idle"
        }
    }

    public var attentionRank: Int {
        switch self {
        case .needsPermission: 0
        case .waitingForReply: 1
        case .doneUnseen: 2
        case .working: 3
        case .idle: 4
        }
    }

    public var needsAttention: Bool {
        self == .needsPermission || self == .waitingForReply
    }
}
