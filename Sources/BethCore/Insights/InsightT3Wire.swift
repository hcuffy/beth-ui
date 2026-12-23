import Foundation

struct InsightT3WireEvent: Codable, Equatable, Sendable {
    var time: Double
    var prompt: String
}

struct InsightT3WireSession: Codable, Equatable, Sendable {
    var id: String
    var events: [InsightT3WireEvent]
}

struct InsightT3WireResult: Codable, Equatable, Sendable {
    static let currentVersion = 1
    static let maximumOutputBytes = 16 * 1024 * 1024
    static let maximumIdLength = 256
    static let reportedOutcomes: Set<InsightT3ReadOutcome> = [.read, .busy, .unreadable]

    var version = InsightT3WireResult.currentVersion
    var outcome: InsightT3ReadOutcome
    var bytesRead: Int
    var sessions: [InsightT3WireSession]

    init(result: InsightT3ReadResult) {
        outcome = result.outcome
        bytesRead = result.bytesRead
        sessions = result.sessions.map { session in
            InsightT3WireSession(
                id: session.id,
                events: session.events.compactMap { event in
                    guard case .prompt(let text) = event.kind else { return nil }
                    return InsightT3WireEvent(time: event.date.timeIntervalSince1970, prompt: text)
                })
        }
    }

    func encoded() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) }
    }

    static func parse(_ text: String) -> InsightT3ReadResult {
        let failure = InsightT3ReadResult(outcome: .failed)
        guard text.utf8.count <= maximumOutputBytes,
            let wire = try? JSONDecoder().decode(InsightT3WireResult.self, from: Data(text.utf8)),
            wire.version == currentVersion, reportedOutcomes.contains(wire.outcome), wire.bytesRead >= 0,
            let sessions = wire.validatedSessions()
        else { return failure }
        return InsightT3ReadResult(sessions: sessions, bytesRead: wire.bytesRead, outcome: wire.outcome)
    }

    private func validatedSessions() -> [InsightParsedSession]? {
        guard sessions.count <= InsightT3SessionReader.maximumRows else { return nil }
        var total = 0
        var result: [InsightParsedSession] = []
        for session in sessions {
            total += session.events.count
            guard total <= InsightT3SessionReader.maximumRows, !session.id.isEmpty, session.id.count <= Self.maximumIdLength else { return nil }
            var events: [InsightSessionEvent] = []
            for event in session.events {
                let prompt = String(ControlCharacterSanitizer.sanitized(event.prompt).prefix(InsightT3SessionReader.maximumTextLength))
                guard event.time.isFinite, !prompt.isEmpty else { return nil }
                events.append(InsightSessionEvent(date: Date(timeIntervalSince1970: event.time), kind: .prompt(prompt)))
            }
            result.append(InsightParsedSession(id: session.id, events: events, tool: .t3Code))
        }
        return result
    }
}
