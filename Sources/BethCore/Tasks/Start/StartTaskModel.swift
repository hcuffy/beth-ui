import Foundation
import Observation

public struct StartTaskEnvironment: Sendable {
    public var repositories: [GitRepository]
    public var settings: StartTaskSettings
    public var runner: StartTaskRunnerDependencies

    public init(repositories: [GitRepository], settings: StartTaskSettings, runner: StartTaskRunnerDependencies) {
        self.repositories = repositories
        self.settings = settings
        self.runner = runner
    }
}

public enum StartTaskPhase: Equatable, Sendable {
    case loadingOrigins
    case editing
    case running
    case finished(StartTaskResult)
}

@MainActor
@Observable
public final class StartTaskModel {
    public let item: WorkItem
    public private(set) var phase: StartTaskPhase = .loadingOrigins
    public private(set) var plan: StartTaskPlan?
    public private(set) var defaultBranch: String?
    public private(set) var remoteName: String?
    public private(set) var remoteProblem: GitRemoteError?

    @ObservationIgnored public var onLaunch: (@MainActor (StartTaskLaunch) -> Void)?
    @ObservationIgnored private let environment: StartTaskEnvironment
    @ObservationIgnored private var context: StartTaskContext?
    @ObservationIgnored private var hasLoaded = false

    public init(item: WorkItem, environment: StartTaskEnvironment) {
        self.item = item
        self.environment = environment
    }

    public var repositories: [GitRepository] { environment.repositories }

    public var otherRepositories: [GitRepository] {
        let suggested = Set((plan?.suggestedRepositories ?? []).map(\.path))
        return environment.repositories.filter { !suggested.contains($0.path) }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    public var isBlockedByRemote: Bool {
        remoteProblem != nil && plan?.isEnabled(.createBranch) == true
    }

    public var canStart: Bool {
        phase == .editing && (plan?.canRun ?? false) && plan?.steps.contains { $0.isEnabled } == true && !isBlockedByRemote
    }

    private var base: StartTaskBase {
        StartTaskBase(remote: remoteName, branch: defaultBranch)
    }

    public func stepDescription(_ step: StartTaskStep) -> String {
        guard let plan else { return "" }
        return StartTaskStepDescriber.description(of: step, in: plan, base: base)
    }

    public func load() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        var origins: [String: RemoteRepository] = [:]
        for repository in environment.repositories {
            let override = environment.settings.gitRemoteOverrides[repository.path]
            if let remote = await environment.runner.queries.remoteRepository(path: repository.path, override: override) {
                origins[repository.path] = remote
            }
        }
        let loaded = StartTaskContext(repositories: environment.repositories, origins: origins, settings: environment.settings)
        context = loaded
        let initial = StartTaskPlanner.plan(for: item, repository: nil, context: loaded)
        plan = initial
        phase = .editing
        await refreshLiveRefusal(for: initial.repository)
        await refreshDefaultBranch(for: initial.repository)
    }

    public func selectRepository(path: String?) async {
        guard let plan, let context else { return }
        let repository = environment.repositories.first { $0.path == path }
        self.plan = StartTaskPlanner.applying(
            StartTaskEdit(repository: repository, branchName: plan.branchName, useWorktree: plan.useWorktree), to: plan, context: context)
        await refreshLiveRefusal(for: repository)
        await refreshDefaultBranch(for: repository)
    }

    public func setBranchName(_ name: String) {
        guard let plan, let context else { return }
        self.plan = StartTaskPlanner.applying(
            StartTaskEdit(repository: plan.repository, branchName: name, useWorktree: plan.useWorktree), to: plan, context: context)
    }

    public func setUsesWorktree(_ isOn: Bool) {
        guard let plan, let context else { return }
        self.plan = StartTaskPlanner.applying(
            StartTaskEdit(repository: plan.repository, branchName: plan.branchName, useWorktree: isOn), to: plan, context: context)
    }

    public func setEnabled(_ isEnabled: Bool, for step: StartTaskStep) {
        plan?.setEnabled(isEnabled, for: step)
    }

    public func start() async {
        guard canStart, let plan else { return }
        phase = .running
        let result = await StartTaskRunner(dependencies: environment.runner, remoteOverrides: environment.settings.gitRemoteOverrides).run(plan)
        phase = .finished(result)
        if let launch = result.launch { onLaunch?(launch) }
    }

    private func refreshLiveRefusal(for repository: GitRepository?) async {
        guard let repository else { return }
        let refusal = await environment.runner.git.writeRefusal(path: repository.path)
        context?.liveRefusals[repository.path] = refusal
        guard let plan, let context, plan.repository?.path == repository.path else { return }
        self.plan = StartTaskPlanner.applying(
            StartTaskEdit(repository: plan.repository, branchName: plan.branchName, useWorktree: plan.useWorktree), to: plan, context: context)
    }

    private func refreshDefaultBranch(for repository: GitRepository?) async {
        defaultBranch = nil
        remoteName = nil
        remoteProblem = nil
        guard let repository else { return }
        let override = environment.settings.gitRemoteOverrides[repository.path]
        do {
            let found = try await environment.runner.queries.resolveBase(path: repository.path, override: override)
            guard plan?.repository?.path == repository.path else { return }
            defaultBranch = found.branch
            remoteName = found.remote
        } catch {
            guard plan?.repository?.path == repository.path else { return }
            remoteProblem = error
            if case .defaultBranchUnknown(let remote) = error { remoteName = remote }
        }
    }
}
