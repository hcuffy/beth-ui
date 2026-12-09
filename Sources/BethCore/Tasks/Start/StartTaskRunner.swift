import Foundation

public enum StartTaskStepOutcome: Sendable, Equatable {
    case succeeded
    case failed(String)
    case skipped
}

public struct StartTaskStepResult: Sendable, Equatable, Identifiable {
    public var step: StartTaskStep
    public var outcome: StartTaskStepOutcome

    public var id: StartTaskStep { step }
}

public struct StartTaskResult: Sendable, Equatable {
    public var results: [StartTaskStepResult]
    public var launch: StartTaskLaunch?
    public var refusal: String?

    public func outcome(of step: StartTaskStep) -> StartTaskStepOutcome? {
        results.first { $0.step == step }?.outcome
    }
}

public struct StartTaskRunnerDependencies: Sendable {
    public var git: GitActionService
    public var queries: GitRepositoryQueries
    public var startTimer: @Sendable (String) async -> StartTaskStepOutcome
    public var markStarted: @Sendable (StartTaskPlan) async -> StartTaskStepOutcome

    public init(
        git: GitActionService, queries: GitRepositoryQueries, startTimer: @escaping @Sendable (String) async -> StartTaskStepOutcome,
        markStarted: @escaping @Sendable (StartTaskPlan) async -> StartTaskStepOutcome
    ) {
        self.git = git
        self.queries = queries
        self.startTimer = startTimer
        self.markStarted = markStarted
    }
}

public struct StartTaskRunner: Sendable {
    private let dependencies: StartTaskRunnerDependencies
    private let remoteOverrides: [String: GitRemoteOverride]

    public init(dependencies: StartTaskRunnerDependencies, remoteOverrides: [String: GitRemoteOverride] = [:]) {
        self.dependencies = dependencies
        self.remoteOverrides = remoteOverrides
    }

    public func run(_ plan: StartTaskPlan) async -> StartTaskResult {
        guard plan.canRun, let repository = plan.repository else {
            let reason = plan.blockers.first?.message ?? StartTaskBlocker.noRepository.message
            return StartTaskResult(results: plan.steps.map { StartTaskStepResult(step: $0.step, outcome: .skipped) }, launch: nil, refusal: reason)
        }
        var results: [StartTaskStepResult] = []
        var directory = repository.path
        var gitFailed = false
        for stepPlan in plan.steps {
            let step = stepPlan.step
            guard stepPlan.isEnabled, !gitFailed else {
                results.append(StartTaskStepResult(step: step, outcome: .skipped))
                continue
            }
            let outcome: StartTaskStepOutcome
            switch step {
            case .createBranch:
                outcome = await createBranch(plan, in: repository)
                if case .failed = outcome { gitFailed = true }
                if case .succeeded = outcome, plan.useWorktree, let path = plan.worktreePath { directory = path }
            case .startTimer: outcome = await dependencies.startTimer(plan.timerNote)
            case .markStarted: outcome = await dependencies.markStarted(plan)
            case .openClaude: outcome = launchOutcome(plan)
            }
            results.append(StartTaskStepResult(step: step, outcome: outcome))
        }
        let opened = results.contains { $0.step == .openClaude && $0.outcome == .succeeded }
        let launch = opened ? StartTaskLaunch(directory: directory, modelId: plan.modelId, prompt: plan.prompt) : nil
        return StartTaskResult(results: results, launch: launch, refusal: nil)
    }

    private func launchOutcome(_ plan: StartTaskPlan) -> StartTaskStepOutcome {
        do {
            _ = try TerminalLaunch.claude(modelId: plan.modelId, prompt: plan.prompt)
            return .succeeded
        } catch {
            return .failed(error.message)
        }
    }

    private func createBranch(_ plan: StartTaskPlan, in repository: GitRepository) async -> StartTaskStepOutcome {
        let override = remoteOverrides[repository.path]
        let remote: String
        do {
            remote = try await dependencies.queries.resolveRemote(path: repository.path, override: override)
        } catch {
            return .failed(error.message)
        }
        let fetch = await dependencies.git.perform(.fetchRemote(remote), in: repository)
        if let failure = Self.failure(fetch) { return .failed(failure) }
        let defaultBranch: String
        do {
            defaultBranch = try await dependencies.queries.resolveDefaultBranch(path: repository.path, remote: remote, override: override)
        } catch {
            return .failed(error.message)
        }
        let action: GitAction
        if plan.useWorktree, let path = plan.worktreePath {
            action = .addWorktree(WorktreeRequest(branch: plan.branchName, path: path, defaultBranch: defaultBranch, remote: remote))
        } else {
            action = .switchToNewBranch(branch: plan.branchName, defaultBranch: defaultBranch, remote: remote)
        }
        let outcome = await dependencies.git.perform(action, in: repository)
        return Self.failure(outcome).map(StartTaskStepOutcome.failed) ?? .succeeded
    }

    private static func failure(_ outcome: GitActionOutcome) -> String? {
        switch outcome {
        case .succeeded: nil
        case .failed(let failure): failure.message
        case .refused(let message): message
        }
    }
}
