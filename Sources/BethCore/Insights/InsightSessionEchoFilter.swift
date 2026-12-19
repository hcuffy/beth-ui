import Foundation

enum InsightSessionEchoFilter {
    static let window: TimeInterval = 300

    static func removingEchoes(_ sessions: [InsightParsedSession]) -> [InsightParsedSession] {
        var others: [String: [Date]] = [:]
        for session in sessions where session.tool != .t3Code {
            for event in session.events {
                guard case .prompt(let text) = event.kind else { continue }
                others[normalized(text), default: []].append(event.date)
            }
        }
        return sessions.map { session in
            guard session.tool == .t3Code else { return session }
            var copy = session
            copy.events = session.events.filter { event in
                guard case .prompt(let text) = event.kind else { return true }
                let dates = others[normalized(text)] ?? []
                return !dates.contains { abs($0.timeIntervalSince(event.date)) <= window }
            }
            return copy
        }
    }

    private static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).prefix(40).joined(separator: " ").lowercased()
    }
}
