import Foundation

public struct AttentionEvent: Sendable, Equatable {
    public let sessionId: String
    public let title: String
    public let status: AgentStatus
    public let configLabel: String
    public let paneId: String?
}

public struct AttentionTransitionDetector: Sendable {
    public static let cooldown: TimeInterval = 30

    private var previous: [String: AgentStatus] = [:]
    private var lastNotified: [String: Date] = [:]
    private var hasLoaded = false

    public init() {}

    public mutating func detect(_ sessions: [SessionSnapshot], now: Date) -> [AttentionEvent] {
        defer {
            previous = Dictionary(sessions.map { ($0.id, $0.status) }, uniquingKeysWith: { first, _ in first })
            hasLoaded = true
        }
        guard hasLoaded else { return [] }
        var events: [AttentionEvent] = []
        for session in sessions where session.status.needsAttention && previous[session.id]?.needsAttention != true {
            if let last = lastNotified[session.id], now.timeIntervalSince(last) < Self.cooldown { continue }
            lastNotified[session.id] = now
            events.append(
                AttentionEvent(
                    sessionId: session.id, title: session.title, status: session.status, configLabel: session.configLabel, paneId: session.paneId
                ))
        }
        return events
    }
}
