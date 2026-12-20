import CryptoKit
import Foundation

public enum InsightKind: String, Codable, CaseIterable, Sendable {
    case createSkill
    case adjustSkill
    case removeSkill
    case installApp
    case automateStep
    case fixRecurringFailure
    case repeatedWorkflow
    case recurringCorrection
    case failureGuardrail
    case periodicCheck

    public var scenarioCategory: String? {
        switch self {
        case .repeatedWorkflow: "Repeated workflow"
        case .recurringCorrection: "Recurring correction"
        case .failureGuardrail: "Failing command"
        case .periodicCheck: "Periodic check"
        default: nil
        }
    }

    public var title: String {
        switch self {
        case .createSkill: "Create a skill"
        case .adjustSkill: "Adjust a skill"
        case .removeSkill: "Remove a skill"
        case .installApp: "Install an app"
        case .automateStep: "Automate a step"
        case .fixRecurringFailure: "Fix a recurring failure"
        case .repeatedWorkflow: "Create a reusable workflow"
        case .recurringCorrection: "Encode a rule"
        case .failureGuardrail: "Add a guardrail"
        case .periodicCheck: "Make it a routine"
        }
    }
}

public enum InsightSchedule: String, Codable, CaseIterable, Identifiable, Sendable {
    case manualOnly
    case daily
    case weekly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .manualOnly: "Manual only"
        case .daily: "Daily"
        case .weekly: "Weekly"
        }
    }

    public var interval: TimeInterval? {
        switch self {
        case .manualOnly: nil
        case .daily: 24 * 3600
        case .weekly: 7 * 24 * 3600
        }
    }
}

public struct InsightEvidence: Codable, Equatable, Sendable {
    public var count: Int
    public var window: DateInterval
    public var examples: [String]
    public var tools: [InsightSessionTool] = []

    public init(count: Int, window: DateInterval, examples: [String]) {
        self.count = count
        self.window = window
        self.examples = Array(examples.prefix(3))
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        count = try container.decode(Int.self, forKey: .count)
        window = try container.decode(DateInterval.self, forKey: .window)
        examples = try container.decode([String].self, forKey: .examples)
        tools = try container.decodeIfPresent([InsightSessionTool].self, forKey: .tools) ?? []
    }
}

public struct InsightOutcome: Codable, Equatable, Sendable {
    public var countBefore: Int
    public var countAfter: Int
    public var window: DateInterval

    public init(countBefore: Int, countAfter: Int, window: DateInterval) {
        self.countBefore = countBefore
        self.countAfter = countAfter
        self.window = window
    }

    public var didImprove: Bool { countAfter < countBefore }
}

public struct InsightAcceptance: Codable, Equatable, Sendable {
    public var acceptedAt: Date
    public var countBefore: Int

    public init(acceptedAt: Date, countBefore: Int) {
        self.acceptedAt = acceptedAt
        self.countBefore = countBefore
    }
}

public enum InsightStatus: Codable, Equatable, Sendable {
    case new
    case dismissed
    case accepted(InsightAcceptance)
    case verified(InsightOutcome)
}

public enum InsightIdentity {
    public static func id(kind: InsightKind, signalKey: String) -> String {
        let digest = SHA256.hash(data: Data("\(kind.rawValue)|\(signalKey)".utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

public struct Insight: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: InsightKind
    public var signalKey: String
    public var title: String
    public var evidence: InsightEvidence
    public var estimatedMinutesPerWeek: Int?
    public var status: InsightStatus
    public var createdAt: Date
    public var lastSeenAt: Date
    public var relatedInsightId: String?

    public init(
        kind: InsightKind, signalKey: String, title: String, evidence: InsightEvidence, createdAt: Date
    ) {
        id = InsightIdentity.id(kind: kind, signalKey: signalKey)
        self.kind = kind
        self.signalKey = signalKey
        self.title = title
        self.evidence = evidence
        estimatedMinutesPerWeek = nil
        status = .new
        self.createdAt = createdAt
        lastSeenAt = createdAt
        relatedInsightId = nil
    }
}

extension Insight {
    func sanitized() -> Insight {
        let configuration = InsightPrivacyGuard.current
        let session = InsightRedactionSession()
        var copy = self
        copy.signalKey = InsightRedactor.redactKey(signalKey, configuration: configuration, session: InsightRedactionSession())
        copy.title = InsightRedactor.redact(title, configuration: configuration, session: session)
        copy.evidence.examples = evidence.examples.prefix(3).map { InsightRedactor.redact($0, configuration: configuration, session: session) }
        copy.id = InsightIdentity.id(kind: kind, signalKey: copy.signalKey)
        return copy
    }
}
