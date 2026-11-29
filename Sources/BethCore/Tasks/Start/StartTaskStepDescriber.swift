import Foundation

public enum StartTaskStepDescriber {
    public static func description(of step: StartTaskStep, in plan: StartTaskPlan, defaultBranch: String?) -> String {
        switch step {
        case .createBranch: createBranch(plan, defaultBranch: defaultBranch)
        case .startTimer: "Start the TMetric timer with the note \"\(plan.timerNote)\". A running timer is stopped first."
        case .markStarted: markStarted(plan)
        case .openClaude:
            "Open Claude with model \(plan.modelId) in \(launchDirectory(plan)) in \(plan.opensHerdrTab ? "a herdr tab (the Beth terminal if herdr is not available)" : "the Beth terminal")."
        }
    }

    public static func launchDirectory(_ plan: StartTaskPlan) -> String {
        if plan.isEnabled(.createBranch), plan.useWorktree, let path = plan.worktreePath { return path }
        return plan.repository?.path ?? "the repository"
    }

    public static func gitCommands(for plan: StartTaskPlan, defaultBranch: String?) -> [String] {
        let base = defaultBranch ?? "main"
        let switchAction: GitAction
        if plan.useWorktree, let path = plan.worktreePath {
            switchAction = .addWorktree(WorktreeRequest(branch: plan.branchName, path: path, defaultBranch: base))
        } else {
            switchAction = .switchToNewBranch(branch: plan.branchName, defaultBranch: base)
        }
        return [GitAction.fetchOrigin, switchAction].compactMap { action in
            (try? action.arguments()).map { (["git"] + $0).joined(separator: " ") }
        }
    }

    private static func createBranch(_ plan: StartTaskPlan, defaultBranch: String?) -> String {
        let commands = gitCommands(for: plan, defaultBranch: defaultBranch)
        guard !commands.isEmpty else { return "Create the branch \(plan.branchName)." }
        let suffix = defaultBranch == nil ? " (the base is the default branch of origin, looked up when it runs)" : ""
        return "Run " + commands.joined(separator: ", then ") + suffix + "."
    }

    private static func markStarted(_ plan: StartTaskPlan) -> String {
        switch plan.item.source {
        case .linear: "Move the Linear issue \(plan.item.identifier) to a started state."
        case .github, .gitlab: "Add the label \"\(plan.label)\" to \(plan.item.source.displayName) item \(plan.item.identifier)."
        }
    }
}
