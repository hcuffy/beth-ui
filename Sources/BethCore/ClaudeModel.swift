import Foundation

public struct ClaudeModel: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let summary: String

    public static let catalog: [ClaudeModel] = [
        ClaudeModel(id: "claude-opus-5-5", displayName: "Opus 5.5", summary: "Long agent and knowledge work, planning"),
        ClaudeModel(id: "claude-sonnet-5-5", displayName: "Sonnet 5.5", summary: "Coding and writing"),
        ClaudeModel(id: "claude-haiku-5-5", displayName: "Haiku 5.5", summary: "Fast and cheap bulk jobs"),
        ClaudeModel(id: "claude-fable-5-2", displayName: "Fable 5.2", summary: "Most capable, for the hardest tasks"),
    ]

    private static let allowedPunctuation = Set("._:[]-")

    public static func isValidIdentifier(_ id: String) -> Bool {
        !id.isEmpty && !id.hasPrefix("-") && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || allowedPunctuation.contains($0)) }
    }

    public static let defaultLabel = "Claude Code default"

    public static func modelArguments(for modelId: String?) -> [String]? {
        guard let modelId else { return [] }
        return isValidIdentifier(modelId) ? ["--model", modelId] : nil
    }

    public static func launchLabel(for modelId: String?) -> String {
        modelId ?? defaultLabel
    }

    public static func named(_ id: String) -> ClaudeModel? {
        catalog.first { $0.id == id }
    }

    public static func displayName(for id: String?) -> String {
        guard let id else { return defaultLabel }
        return named(id)?.displayName ?? id
    }
}
