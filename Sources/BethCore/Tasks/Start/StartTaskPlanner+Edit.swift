import Foundation

public struct StartTaskEdit: Sendable, Equatable {
    public var repository: GitRepository?
    public var branchName: String
    public var useWorktree: Bool

    public init(repository: GitRepository?, branchName: String, useWorktree: Bool) {
        self.repository = repository
        self.branchName = branchName
        self.useWorktree = useWorktree
    }
}

extension StartTaskPlanner {
    public static func applying(_ edit: StartTaskEdit, to plan: StartTaskPlan, context: StartTaskContext) -> StartTaskPlan {
        var result = plan
        let branch = edit.branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        let worktreePath = edit.repository.map { StartTaskWorktreePath.path(repositoryPath: $0.path, branch: branch) }
        result.repository = edit.repository
        result.branchName = branch
        result.useWorktree = edit.useWorktree
        result.worktreePath = edit.useWorktree ? worktreePath : nil
        result.problems = problems(repository: edit.repository, target: (branch, worktreePath), context: context)
        return result
    }
}
