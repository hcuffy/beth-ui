import Foundation

public enum ModelRole: String, CaseIterable, Identifiable, Sendable {
    case advisor
    case worker
    case bulk
    case escalation

    public var id: String { rawValue }

    public var defaultModelId: String {
        switch self {
        case .advisor: "claude-opus-5-5"
        case .worker: "claude-sonnet-5-5"
        case .bulk: "claude-haiku-5-5"
        case .escalation: "claude-fable-5-2"
        }
    }

    public var roleName: String {
        switch self {
        case .advisor: "Advisor"
        case .worker: "Worker"
        case .bulk: "Bulk"
        case .escalation: "Escalation"
        }
    }

    public var displayName: String {
        switch self {
        case .advisor: "Opus 5.5"
        case .worker: "Sonnet 5.5"
        case .bulk: "Haiku 5.5"
        case .escalation: "Fable 5.2"
        }
    }

    public var purpose: String {
        switch self {
        case .advisor: "Starts every task: plans, splits the work, hands it out and reviews the result."
        case .worker: "Does the coding and writing steps handed off by the advisor."
        case .bulk: "Cheap high-volume jobs such as sorting, triage and pulling data out of text."
        case .escalation: "Only when the advisor got a big plan wrong, and only after you say so."
        }
    }

    public var additionalUse: String? {
        self == .worker ? "Also used for \"AI resolve\" of merge conflicts in the conflict resolver." : nil
    }
}
