import Foundation

struct InsightSkillInfo: Equatable, Sendable {
    var name: String
    var description: String
    var path: String
    var modifiedAt: Date?
}

struct InsightCommandFailure: Equatable, Sendable {
    var words: [String]
    var step: String
}

enum InsightSessionEventKind: Equatable, Sendable {
    case prompt(String)
    case skillToolUse(String)
    case slashCommand(String)
    case commandFailure(InsightCommandFailure)
    case errorResult(String)
}

struct InsightSessionEvent: Equatable, Sendable {
    var date: Date
    var kind: InsightSessionEventKind
}

struct InsightParsedSession: Equatable, Sendable {
    var id: String
    var events: [InsightSessionEvent]
    var tool: InsightSessionTool = .claudeCode
}

struct InsightScopedEvent: Equatable, Sendable {
    var session: String
    var tool: InsightSessionTool
    var event: InsightSessionEvent
}

struct InsightSignalOutput: Sendable {
    var insights: [Insight] = []
    var occurrences: [String: [Date]] = [:]

    mutating func append(_ other: InsightSignalOutput) {
        insights.append(contentsOf: other.insights)
        occurrences.merge(other.occurrences) { first, _ in first }
    }
}

struct InsightDraft: Sendable {
    var kind: InsightKind
    var key: String
    var title: String
    var count: Int
    var windowDays: Int
    var examples: [String] = []
    var tools: [InsightSessionTool] = []
    var hasEstimateBasis = true
}

struct InsightAnalysisInput: Sendable {
    static let day: TimeInterval = 24 * 3600

    var now: Date
    var skills: [InsightSkillInfo]?
    var sessions: [InsightParsedSession]?
    var trackedKeys: Set<String> = []

    func cutoff(days: Int) -> Date { now - Double(days) * Self.day }

    func insight(from draft: InsightDraft) -> Insight {
        let window = Double(draft.windowDays) * Self.day
        let configuration = InsightPrivacyGuard.current
        let session = InsightRedactionSession()
        let title = InsightRedactor.redact(draft.title, configuration: configuration, session: session)
        let examples = draft.examples.map { InsightRedactor.redact($0, configuration: configuration, session: session) }
        let key = InsightRedactor.redactKey(draft.key, configuration: configuration, session: InsightRedactionSession())
        var insight = Insight(
            kind: draft.kind, signalKey: key, title: title,
            evidence: InsightEvidence(count: draft.count, window: DateInterval(start: now - window, end: now), examples: examples),
            createdAt: now)
        insight.evidence.tools = Array(Set(draft.tools)).sorted()
        if draft.hasEstimateBasis {
            insight.estimatedMinutesPerWeek = InsightEstimate.minutesPerWeek(count: draft.count, window: window, kind: draft.kind)
        }
        return insight
    }

    func scopedEvents() -> [InsightScopedEvent] {
        let start = cutoff(days: 30)
        return (sessions ?? []).flatMap { session in
            session.events.filter { $0.date >= start }.map { InsightScopedEvent(session: session.id, tool: session.tool, event: $0) }
        }
    }

    func keyedEvents() -> [(session: String, event: InsightSessionEvent)] {
        let start = cutoff(days: 30)
        return (sessions ?? []).flatMap { session in
            session.events.filter { $0.date >= start }.map { (session.id, $0) }
        }
    }
}

enum InsightKeys {
    static func make(_ prefix: String, _ text: String) -> String {
        InsightRedactor.redactKey("\(prefix): \(text)")
    }
}
