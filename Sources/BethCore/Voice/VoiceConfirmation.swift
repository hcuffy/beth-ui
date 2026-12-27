import Foundation

public struct VoiceConfirmation: Equatable, Sendable {
    public enum Subject: Equatable, Sendable {
        case action(VoiceAction)
        case paletteItem(id: String, title: String)
        case agentReply(sessionId: String, target: String, message: String)
    }

    public enum Input: Equatable, Sendable {
        case voice(utterance: Int)
        case click
        case returnKey
    }

    public static let lifetime: TimeInterval = 15
    public static let returnKeyGuard: TimeInterval = 0.6

    public let subject: Subject
    public let effect: String
    public let utterance: Int
    public let createdAt: Date
    public internal(set) var keyedAt: Date?

    public var title: String {
        if case .agentReply(_, let target, _) = subject { "Send this to \(target)?" } else { effect }
    }

    public var detail: String? {
        if case .agentReply(_, _, let message) = subject { message } else { nil }
    }

    public var expiresAt: Date { createdAt.addingTimeInterval(Self.lifetime) }

    public var acceptsReturnKey: Bool {
        if case .agentReply = subject { false } else { true }
    }

    public func isExpired(at date: Date) -> Bool {
        date >= expiresAt
    }

    public func accepts(_ input: Input, at date: Date) -> Bool {
        guard !isExpired(at: date) else { return false }
        switch input {
        case .voice(let confirming): return confirming > utterance
        case .click: return true
        case .returnKey: return acceptsReturnKey && date.timeIntervalSince(keyedAt ?? createdAt) >= Self.returnKeyGuard
        }
    }
}
