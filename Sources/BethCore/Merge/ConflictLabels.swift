import Foundation

public struct ConflictLabelContext: Sendable, Equatable {
    public var operation: RepositoryOperation
    public var currentBranch: String
    public var incomingName: String
    public var upstreamName: String
    public var commit: CommitSummary?

    public init(
        operation: RepositoryOperation, currentBranch: String = "HEAD", incomingName: String = "", upstreamName: String = "",
        commit: CommitSummary? = nil
    ) {
        self.operation = operation
        self.currentBranch = currentBranch
        self.incomingName = incomingName
        self.upstreamName = upstreamName
        self.commit = commit
    }
}

public struct ConflictLabels: Sendable, Equatable {
    public let ours: String
    public let theirs: String

    public static func make(_ context: ConflictLabelContext) -> ConflictLabels {
        let commitText = context.commit?.display ?? context.incomingName
        switch context.operation {
        case .merge:
            return ConflictLabels(ours: "Your branch (\(context.currentBranch))", theirs: "Incoming (\(context.incomingName))")
        case .rebase:
            return ConflictLabels(ours: "Upstream (\(context.upstreamName))", theirs: "Your commit (\(commitText))")
        case .cherryPick:
            return ConflictLabels(ours: "Your branch (\(context.currentBranch))", theirs: "Cherry-pick (\(commitText))")
        case .revert:
            return ConflictLabels(ours: "Your branch (\(context.currentBranch))", theirs: "Revert (\(commitText))")
        }
    }

    public static let plain = ConflictLabels(ours: "Ours", theirs: "Theirs")
}
