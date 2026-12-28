import Foundation
import Testing

@testable import BethCore

@MainActor
struct StartTaskModelTests {
    private func repository(_ path: String, branches: [String] = ["main"]) -> GitRepository {
        let status = GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: 0)
        let listings = GitRepositoryListings(
            branches: branches.map { GitBranch(name: $0, lastCommitDate: nil, isCurrent: $0 == "main") }, worktrees: [])
        return GitRepository(path: path, status: status, listings: listings)
    }

    private func model(repositories: [GitRepository], remotes: String = "origin\n") -> StartTaskModel {
        let commands = FakeCommandRunner { request in
            if GitInvocation.subcommand(of: request) == "remote", !request.arguments.contains("get-url") {
                return CommandResult(standardOutput: remotes)
            }
            if request.arguments.contains("get-url") { return CommandResult(standardOutput: "https://github.com/example/app.git\n") }
            if request.arguments.contains("symbolic-ref") { return CommandResult(standardOutput: "origin/main\n") }
            return CommandResult(standardOutput: "")
        }
        let runner = StartTaskRunnerDependencies(
            git: GitActionService(runnerFactory: { _ in commands }, inheritedEnvironment: [:]),
            queries: GitRepositoryQueries(runner: commands, limiter: AsyncSemaphore(limit: 2)),
            startTimer: { _ in .succeeded }, markStarted: { _ in .succeeded })
        var item = WorkItem(
            source: .github, kind: .issue, identifier: "#7", title: "Add export",
            url: URL(string: "https://example.com/7") ?? URL(fileURLWithPath: "/"))
        item.projectPath = "example/app"
        let settings = StartTaskSettings(
            remoteConfiguration: RemoteSourceConfiguration(githubBaseUrl: "https://github.com", gitlabBaseUrl: "https://gitlab.example.com"))
        return StartTaskModel(item: item, environment: StartTaskEnvironment(repositories: repositories, settings: settings, runner: runner))
    }

    @Test func loadingSuggestsTheMatchingRepositoryAndReadsTheDefaultBranch() async {
        let subject = model(repositories: [repository("/work/a"), repository("/work/b")])
        await subject.load()
        #expect(subject.phase == .editing)
        #expect(subject.plan?.repository?.path == "/work/a")
        #expect(subject.defaultBranch == "main")
        #expect(subject.otherRepositories.isEmpty)
    }

    @Test func editingTheBranchRevalidatesIt() async {
        let subject = model(repositories: [repository("/work/a", branches: ["main", "feature/taken"])])
        await subject.load()
        subject.setBranchName("bad name")
        #expect(subject.plan?.blockers.contains(.invalidBranchName("bad name")) == true)
        #expect(!subject.canStart)
        subject.setBranchName("feature/taken")
        #expect(subject.plan?.blockers.contains(.branchExists("feature/taken")) == true)
        subject.setBranchName("feature/new")
        #expect(subject.canStart)
    }

    @Test func descriptionsNameTheExactGitCommands() async {
        let subject = model(repositories: [repository("/work/a")])
        await subject.load()
        let text = subject.stepDescription(.createBranch)
        #expect(text.contains("git fetch origin --prune"))
        #expect(text.contains("git switch --quiet --no-track -c feature/7-add-export --end-of-options origin/main"))
        subject.setUsesWorktree(true)
        #expect(subject.stepDescription(.createBranch).contains("git worktree add"))
    }

    @Test func aMissingRemoteBlocksStartOnlyWhileTheBranchStepIsOn() async {
        let subject = model(repositories: [repository("/work/a")], remotes: "")
        await subject.load()
        await subject.selectRepository(path: "/work/a")
        #expect(subject.remoteProblem == .noRemote)
        #expect(subject.isBlockedByRemote)
        #expect(!subject.canStart)
        subject.setEnabled(false, for: .createBranch)
        #expect(!subject.isBlockedByRemote)
        #expect(subject.canStart)
    }
}
