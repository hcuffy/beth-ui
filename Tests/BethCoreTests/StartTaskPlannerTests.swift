import Foundation
import Testing

@testable import BethCore

struct StartTaskPlannerTests {
    private func item(_ source: TaskSource, identifier: String = "#7", project: String? = "example/app", labels: [String] = []) -> WorkItem {
        var value = WorkItem(
            source: source, kind: .issue, identifier: identifier, title: "Add export",
            url: URL(string: "https://example.com/7") ?? URL(fileURLWithPath: "/"))
        value.projectPath = project
        value.labels = labels
        return value
    }

    private func repository(_ path: String, branches: [String] = ["main"], trust: RepositoryTrust = .trusted, dirty: Bool = false) -> GitRepository {
        let status = GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: dirty ? 2 : 0)
        let listings = GitRepositoryListings(
            branches: branches.map { GitBranch(name: $0, lastCommitDate: nil, isCurrent: $0 == "main") }, worktrees: [])
        return GitRepository(path: path, status: status, listings: listings).withTrust(trust)
    }

    private func context(
        repositories: [GitRepository], origins: [String: RemoteRepository] = [:], settings: StartTaskSettings = StartTaskSettings(),
        existing: Set<String> = []
    ) -> StartTaskContext {
        StartTaskContext(repositories: repositories, origins: origins, settings: settings, pathExists: { existing.contains($0) })
    }

    private let configuration = RemoteSourceConfiguration(githubBaseUrl: "https://github.com", gitlabBaseUrl: "https://gitlab.example.com")

    @Test func githubItemMatchesRepositoriesByHostAndPath() {
        let repositories = [repository("/work/a"), repository("/work/b"), repository("/work/c"), repository("/work/d")]
        let origins = [
            "/work/a": RemoteRepository(host: "github.com", path: "example/app"),
            "/work/b": RemoteRepository(host: "github.com", path: "Example/App"),
            "/work/c": RemoteRepository(host: "gitlab.example.com", path: "example/app"),
            "/work/d": RemoteRepository(host: "github.com", path: "example/other"),
        ]
        let settings = StartTaskSettings(remoteConfiguration: configuration)
        let matches = StartTaskPlanner.suggestedRepositories(
            for: item(.github), context: context(repositories: repositories, origins: origins, settings: settings))
        #expect(matches.map(\.path) == ["/work/a", "/work/b"])
        let gitlab = StartTaskPlanner.suggestedRepositories(
            for: item(.gitlab), context: context(repositories: repositories, origins: origins, settings: settings))
        #expect(gitlab.map(\.path) == ["/work/c"])
    }

    @Test func linearItemUsesTheTeamMapping() {
        let repositories = [repository("/work/a"), repository("/work/b")]
        let settings = StartTaskSettings(linearTeamRepositories: ["ABC": "/work/b"])
        let plan = StartTaskPlanner.plan(
            for: item(.linear, identifier: "ABC-5", project: "ABC"), repository: nil, context: context(repositories: repositories, settings: settings)
        )
        #expect(plan.repository?.path == "/work/b")
        let unmapped = StartTaskPlanner.plan(
            for: item(.linear, identifier: "XYZ-1", project: "XYZ"), repository: nil, context: context(repositories: repositories, settings: settings)
        )
        #expect(unmapped.repository == nil)
        #expect(unmapped.blockers == [.noRepository])
    }

    @Test func explicitRepositoryOverridesTheSuggestion() {
        let repositories = [repository("/work/a"), repository("/work/b")]
        let origins = ["/work/a": RemoteRepository(host: "github.com", path: "example/app")]
        let settings = StartTaskSettings(remoteConfiguration: configuration)
        let plan = StartTaskPlanner.plan(
            for: item(.github), repository: repositories[1], context: context(repositories: repositories, origins: origins, settings: settings))
        #expect(plan.repository?.path == "/work/b")
        #expect(plan.suggestedRepositories.map(\.path) == ["/work/a"])
    }

    @Test func defaultStepsForLinearAndCodeHosts() {
        let linear = StartTaskPlanner.plan(
            for: item(.linear, identifier: "ABC-5", project: "ABC"), repository: repository("/work/a"),
            context: context(repositories: [], settings: StartTaskSettings(hasTimer: true)))
        #expect(linear.steps.map(\.step) == [.createBranch, .startTimer, .markStarted, .openClaude])
        #expect(linear.steps.allSatisfy { $0.isEnabled })
        #expect(linear.linearStateName.isEmpty)
        #expect(linear.timerNote.hasPrefix("ABC-5 Add export ("))
        #expect(linear.timerNote.hasSuffix(")"))
        #expect(linear.modelId == nil)
        #expect(linear.branchName == BranchNameBuilder.branchName(for: item(.linear, identifier: "ABC-5", project: "ABC")))
        #expect(!linear.useWorktree)
        let github = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a"), context: context(repositories: [], settings: StartTaskSettings(hasTimer: true)))
        #expect(github.steps.map(\.step) == [.createBranch, .startTimer, .openClaude])
        let labelled = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a"),
            context: context(repositories: [], settings: StartTaskSettings(label: " in-progress ", hasTimer: true)))
        #expect(labelled.steps.map(\.step) == [.createBranch, .startTimer, .markStarted, .openClaude])
        #expect(labelled.label == "in-progress")
    }

    @Test func blockersCoverDirtyUntrustedAndExistingBranch() {
        let name = BranchNameBuilder.branchName(for: item(.github))
        let dirty = StartTaskPlanner.plan(for: item(.github), repository: repository("/work/a", dirty: true), context: context(repositories: []))
        #expect(dirty.blockers == [.dirtyWorkingTree])
        let untrusted = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a", trust: .needsApproval), context: context(repositories: []))
        #expect(untrusted.blockers.count == 1)
        #expect(!untrusted.canRun)
        let existing = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a", branches: ["main", name]), context: context(repositories: []))
        #expect(existing.blockers == [.branchExists(name)])
        var skipped = existing
        skipped.setEnabled(false, for: .createBranch)
        #expect(skipped.canRun)
    }

    @Test func worktreeModeIgnoresDirtyTreeButChecksThePath() {
        let name = BranchNameBuilder.branchName(for: item(.github))
        let path = StartTaskWorktreePath.path(repositoryPath: "/work/a", branch: name)
        let settings = StartTaskSettings(usesWorktree: true)
        let clean = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a", dirty: true), context: context(repositories: [], settings: settings))
        #expect(clean.canRun)
        #expect(clean.worktreePath == path)
        let taken = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a"), context: context(repositories: [], settings: settings, existing: [path]))
        #expect(taken.blockers == [.worktreePathExists(path)])
    }

    @Test func worktreePathIsASiblingFolderWithSlashesReplaced() {
        #expect(StartTaskWorktreePath.path(repositoryPath: "/work/app", branch: "feature/ABC-1-add") == "/work/app-worktrees/feature-ABC-1-add")
        #expect(StartTaskWorktreePath.path(repositoryPath: "/work/app/", branch: "fix/x") == "/work/app-worktrees/fix-x")
    }

    @Test func withoutALinkedTimerThePlanHasNoTimerStep() {
        let linear = StartTaskPlanner.plan(
            for: item(.linear, identifier: "ABC-5", project: "ABC"), repository: repository("/work/a"), context: context(repositories: []))
        #expect(linear.steps.map(\.step) == [.createBranch, .markStarted, .openClaude])
        let github = StartTaskPlanner.plan(for: item(.github), repository: repository("/work/a"), context: context(repositories: []))
        #expect(github.steps.map(\.step) == [.createBranch, .openClaude])
        #expect(!github.isEnabled(.startTimer))
        #expect(github.canRun)
    }

    @Test func aLinkedTimerAddsTheTimerStepAndItsDescription() {
        let plan = StartTaskPlanner.plan(
            for: item(.github), repository: repository("/work/a"), context: context(repositories: [], settings: StartTaskSettings(hasTimer: true)))
        #expect(plan.steps.map(\.step) == [.createBranch, .startTimer, .openClaude])
        let text = StartTaskStepDescriber.description(of: .startTimer, in: plan, defaultBranch: "main")
        #expect(text.hasPrefix("Start the timer with the note"))
        #expect(!text.contains("TMetric"))
    }
}
