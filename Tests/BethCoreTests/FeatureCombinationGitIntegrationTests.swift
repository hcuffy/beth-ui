import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct FeatureCombinationGitIntegrationTests {
    private func startItem() -> WorkItem {
        var value = WorkItem(
            source: .github, kind: .issue, identifier: "GH-1", title: "Fix export",
            url: URL(string: "https://github.com/org/app/issues/1") ?? URL(fileURLWithPath: "/"))
        value.projectPath = "org/app"
        return value
    }

    private func startContext(path: String, origin: String) -> StartTaskContext {
        let repository = GitRepository(
            path: path, status: GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: 0),
            listings: GitRepositoryListings(branches: [GitBranch(name: "main", lastCommitDate: nil, isCurrent: true)], worktrees: []))
        return StartTaskContext(
            repositories: [repository], origins: [path: RemoteRepository(host: "github.com", path: "org/app")],
            settings: StartTaskSettings(usesWorktree: false, hasTimer: false, branchNameTemplate: "feature/{id}-{title}"),
            pathExists: { _ in false })
    }

    @MainActor
    @Test func staleTrustBlocksStartTaskAndAStalePlanCreatesNothing() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try await workspace.makeBareOrigin()
        let path = try await workspace.committedRepository()
        try await workspace.git(["remote", "add", "origin", origin], in: path)
        let stale = await workspace.repositoryModel(at: path)
        #expect(stale.trust == .trusted)
        try await workspace.git(["config", "core.sshCommand", "/bin/false"], in: path)
        let dependencies = StartTaskRunnerDependencies(
            git: workspace.service, queries: workspace.queries, startTimer: { _ in .skipped }, markStarted: { _ in .skipped })
        let context = startContext(path: path, origin: origin)
        let model = StartTaskModel(
            item: startItem(),
            environment: StartTaskEnvironment(repositories: [stale], settings: context.settings, runner: dependencies))
        await model.load()
        await model.selectRepository(path: path)
        #expect(!model.canStart)
        let plan = StartTaskPlanner.plan(for: startItem(), repository: stale, context: context)
        let result = await StartTaskRunner(dependencies: dependencies).run(plan)
        #expect(
            result.outcome(of: .createBranch)
                == .failed("This repository's git settings changed and can run a program. Refresh Projects and approve it first."))
        #expect(result.launch == nil)
        #expect(try await workspace.git(["branch", "--list", "feature/*"], in: path).isEmpty)
    }

    @Test func parallelScansWhilePullUsesStaleTrustStillRefuseWithoutFetch() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        let stale = await workspace.repositoryModel(at: path)
        try await workspace.git(["config", "core.sshCommand", "/bin/false"], in: path)
        let log = RequestLog()
        let runner = CombinationLoggingRunner(log: log, base: IsolatedGitRunner(timeout: 30))
        let reader = GitRepositoryReader(runner: runner, limiter: AsyncSemaphore(limit: 3))
        let service = GitActionService(runnerFactory: { _ in runner }, inheritedEnvironment: [:])
        async let pull = service.perform(.pull, in: stale)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<6 { group.addTask { _ = await reader.read(path: path) } }
        }
        let outcome = await pull
        guard case .refused = outcome else { Issue.record("expected refusal"); return }
        #expect(!log.subcommands.contains("fetch"))
        #expect(!log.subcommands.contains("pull"))
    }

    @Test func rescansAfterRevokedApprovalMatchWriteRefusalOnActions() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path)
        let suiteName = "beth-combo-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let approvals = UserDefaultsRepositoryApprovals(suiteName: suiteName)
        let reader = GitRepositoryReader(
            runner: IsolatedGitRunner(timeout: 30), approvals: approvals, limiter: AsyncSemaphore(limit: 2))
        let fingerprint = try #require(await reader.risk(path: path)?.fingerprint)
        #expect(await reader.approve(path: path, fingerprint: fingerprint))
        var service = workspace.service
        service.approvals = approvals
        #expect(await service.writeRefusal(path: path) == nil)
        reader.revoke(path: path)
        let fresh = await reader.read(path: path)
        #expect(fresh.trust == .needsApproval)
        let model = await workspace.repositoryModel(at: path)
        guard case .refused = await service.perform(.pullRebase, in: model) else {
            Issue.record("expected refusal after revoke")
            return
        }
        #expect(await service.writeRefusal(path: path) != nil)
    }
}

private struct CombinationLoggingRunner: CommandRunner {
    let log: RequestLog
    let base: IsolatedGitRunner

    func run(_ request: CommandRequest) async throws -> CommandResult {
        log.record(request)
        return try await base.run(request)
    }
}
