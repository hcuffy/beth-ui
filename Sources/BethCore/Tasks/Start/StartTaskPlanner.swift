import Foundation

public struct StartTaskPlan: Sendable, Equatable {
    public var item: WorkItem
    public var repository: GitRepository?
    public var suggestedRepositories: [GitRepository]
    public var branchName: String
    public var useWorktree: Bool
    public var worktreePath: String?
    public var steps: [StartTaskStepPlan]
    public var label: String
    public var linearStateName: String
    public var opensHerdrTab: Bool
    public var modelId: String?
    public var prompt: String
    public var timerNote: String
    public var problems: [StartTaskBlocker]

    public func isEnabled(_ step: StartTaskStep) -> Bool {
        steps.first { $0.step == step }?.isEnabled ?? false
    }

    public mutating func setEnabled(_ isEnabled: Bool, for step: StartTaskStep) {
        guard let index = steps.firstIndex(where: { $0.step == step }) else { return }
        steps[index].isEnabled = isEnabled
    }

    public var blockers: [StartTaskBlocker] {
        let createsBranch = isEnabled(.createBranch)
        return problems.filter { problem in
            switch problem {
            case .noRepository, .repositoryUnavailable: true
            case .dirtyWorkingTree: createsBranch && !useWorktree
            case .invalidBranchName, .branchExists: createsBranch
            case .worktreePathExists: createsBranch && useWorktree
            }
        }
    }

    public var canRun: Bool { blockers.isEmpty }
}

public enum StartTaskPlanner {
    public static func suggestedRepositories(for item: WorkItem, context: StartTaskContext) -> [GitRepository] {
        let matches: [GitRepository]
        switch item.source {
        case .github, .gitlab:
            guard let projectPath = item.projectPath?.lowercased() else { return [] }
            matches = context.repositories.filter { repository in
                guard let remote = context.origins[repository.path] else { return false }
                let source = RemoteSourceMatcher.source(for: remote, configuration: context.settings.remoteConfiguration)
                return source == item.source && remote.path.lowercased() == projectPath
            }
        case .linear:
            guard let teamKey = item.projectPath, let path = context.settings.linearTeamRepositories[teamKey] else { return [] }
            matches = context.repositories.filter { $0.path == path }
        }
        return matches.sorted { $0.path < $1.path }
    }

    public static func plan(for item: WorkItem, repository: GitRepository?, context: StartTaskContext) -> StartTaskPlan {
        let suggested = suggestedRepositories(for: item, context: context)
        let chosen = repository ?? suggested.first
        let branch = BranchNameBuilder.branchName(for: item, template: context.settings.branchNameTemplate)
        let useWorktree = context.settings.usesWorktree
        let worktreePath = chosen.map { StartTaskWorktreePath.path(repositoryPath: $0.path, branch: branch) }
        let label = context.settings.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return StartTaskPlan(
            item: item, repository: chosen, suggestedRepositories: suggested, branchName: branch, useWorktree: useWorktree,
            worktreePath: useWorktree ? worktreePath : nil, steps: steps(for: item, label: label, hasTimer: context.settings.hasTimer), label: label,
            linearStateName: context.settings.linearStateName.trimmingCharacters(in: .whitespacesAndNewlines),
            opensHerdrTab: context.settings.opensHerdrTab,
            modelId: context.settings.sessionModelId, prompt: TaskPromptBuilder.prompt(for: item),
            timerNote: TimerNote.make(for: item),
            problems: problems(repository: chosen, target: (branch, worktreePath), context: context))
    }

    private static func steps(for item: WorkItem, label: String, hasTimer: Bool) -> [StartTaskStepPlan] {
        var steps = [StartTaskStepPlan(step: .createBranch, isEnabled: true)]
        if hasTimer { steps.append(StartTaskStepPlan(step: .startTimer, isEnabled: true)) }
        if item.source == .linear || !label.isEmpty {
            steps.append(StartTaskStepPlan(step: .markStarted, isEnabled: true))
        }
        steps.append(StartTaskStepPlan(step: .openClaude, isEnabled: true))
        return steps
    }

    static func problems(
        repository: GitRepository?, target: (branch: String, worktreePath: String?), context: StartTaskContext
    ) -> [StartTaskBlocker] {
        let (branch, worktreePath) = target
        guard let repository else { return [.noRepository] }
        var problems: [StartTaskBlocker] = []
        let refusal = context.liveRefusals[repository.path] ?? GitActionService.refusal(for: repository)
        if let refusal { problems.append(.repositoryUnavailable(refusal)) }
        if repository.isDirty { problems.append(.dirtyWorkingTree) }
        if !GitRefValidator.isValidBranchName(branch) { problems.append(.invalidBranchName(branch)) }
        if repository.branches.contains(where: { $0.name == branch }) { problems.append(.branchExists(branch)) }
        if let worktreePath, context.pathExists(worktreePath) { problems.append(.worktreePathExists(worktreePath)) }
        return problems
    }
}

public enum StartTaskWorktreePath {
    public static func path(repositoryPath: String, branch: String) -> String {
        let trimmed = repositoryPath.hasSuffix("/") ? String(repositoryPath.dropLast()) : repositoryPath
        return "\(trimmed)-worktrees/\(branch.replacingOccurrences(of: "/", with: "-"))"
    }
}
