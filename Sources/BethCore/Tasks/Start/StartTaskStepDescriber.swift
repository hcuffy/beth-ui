import Foundation

public struct StartTaskBase: Sendable, Equatable {
    public var remote: String?
    public var branch: String?

    public init(remote: String? = nil, branch: String? = nil) {
        self.remote = remote
        self.branch = branch
    }
}

public enum StartTaskStepDescriber {
    public static func description(of step: StartTaskStep, in plan: StartTaskPlan, defaultBranch: String?) -> String {
        description(of: step, in: plan, base: StartTaskBase(remote: GitRepositoryQueries.fallbackRemoteName, branch: defaultBranch))
    }

    public static func description(of step: StartTaskStep, in plan: StartTaskPlan, base: StartTaskBase) -> String {
        switch step {
        case .createBranch: createBranch(plan, base: base)
        case .startTimer: "Start the timer with the note \"\(plan.timerNote)\". A running timer is stopped first."
        case .markStarted: markStarted(plan)
        case .openClaude:
            "Open Claude with model \(ClaudeModel.launchLabel(for: plan.modelId)) in \(launchDirectory(plan)) in \(plan.opensHerdrTab ? "a herdr tab (the Beth terminal if herdr is not available)" : "the Beth terminal")."
        }
    }

    public static func launchDirectory(_ plan: StartTaskPlan) -> String {
        if plan.isEnabled(.createBranch), plan.useWorktree, let path = plan.worktreePath { return path }
        return plan.repository?.path ?? "the repository"
    }

    public static func gitCommands(for plan: StartTaskPlan, defaultBranch: String?) -> [String] {
        gitCommands(for: plan, base: StartTaskBase(remote: GitRepositoryQueries.fallbackRemoteName, branch: defaultBranch))
    }

    public static func gitCommands(for plan: StartTaskPlan, base: StartTaskBase) -> [String] {
        let remote = base.remote ?? GitRepositoryQueries.fallbackRemoteName
        let branch = base.branch ?? "main"
        let switchAction: GitAction
        if plan.useWorktree, let path = plan.worktreePath {
            switchAction = .addWorktree(WorktreeRequest(branch: plan.branchName, path: path, defaultBranch: branch, remote: remote))
        } else {
            switchAction = .switchToNewBranch(branch: plan.branchName, defaultBranch: branch, remote: remote)
        }
        return [GitAction.fetchRemote(remote), switchAction].compactMap { action in
            (try? action.arguments()).map { (["git"] + $0).joined(separator: " ") }
        }
    }

    private static func createBranch(_ plan: StartTaskPlan, base: StartTaskBase) -> String {
        let commands = gitCommands(for: plan, base: base)
        guard !commands.isEmpty else { return "Create the branch \(plan.branchName)." }
        let suffix = base.branch == nil ? " (the base is the default branch of \(base.remote ?? "the remote"), looked up when it runs)" : ""
        return "Run " + commands.joined(separator: ", then ") + suffix + "."
    }

    private static func markStarted(_ plan: StartTaskPlan) -> String {
        switch plan.item.source {
        case .linear: "Move the Linear issue \(plan.item.identifier) to a started state."
        case .github, .gitlab: "Add the label \"\(plan.label)\" to \(plan.item.source.displayName) item \(plan.item.identifier)."
        }
    }
}
