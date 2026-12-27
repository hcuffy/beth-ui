import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class CallLog: Sendable {
    private let storage = Mutex<[String]>([])

    var entries: [String] { storage.withLock { $0 } }

    func add(_ entry: String) {
        storage.withLock { $0.append(entry) }
    }
}

struct StartTaskRunnerTests {
    private let repositoryPath = "/work/app"

    private func item(_ source: TaskSource = .linear) -> WorkItem {
        var value = WorkItem(
            source: source, kind: .issue, identifier: "ABC-5", title: "Add export",
            url: URL(string: "https://example.com/5") ?? URL(fileURLWithPath: "/"))
        value.projectPath = "ABC"
        return value
    }

    private func repository(trust: RepositoryTrust = .trusted) -> GitRepository {
        let status = GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: 0)
        let listings = GitRepositoryListings(branches: [GitBranch(name: "main", lastCommitDate: nil, isCurrent: true)], worktrees: [])
        return GitRepository(path: "/work/app", status: status, listings: listings).withTrust(trust)
    }

    private func plan(useWorktree: Bool = false, trust: RepositoryTrust = .trusted) -> StartTaskPlan {
        let context = StartTaskContext(
            repositories: [], origins: [:], settings: StartTaskSettings(usesWorktree: useWorktree, hasTimer: true), pathExists: { _ in false })
        return StartTaskPlanner.plan(for: item(), repository: repository(trust: trust), context: context)
    }

    private func runner(
        log: CallLog, fetchExit: Int32 = 0, hasDefault: Bool = true, switchExit: Int32 = 0, timer: StartTaskStepOutcome = .succeeded,
        mark: StartTaskStepOutcome = .succeeded, remotes: String = "origin\n", overrides: [String: GitRemoteOverride] = [:]
    ) -> StartTaskRunner {
        let commands = FakeCommandRunner { request in
            let arguments = request.arguments
            if GitInvocation.subcommand(of: request) == "config" { return CommandResult(standardOutput: "", exitCode: 1) }
            if ["ls-files", "ls-tree", "--git-common-dir"].contains(where: arguments.contains) { return CommandResult(standardOutput: "") }
            if arguments.contains("fetch") {
                log.add("fetch")
                return CommandResult(standardOutput: "", standardError: fetchExit == 0 ? "" : "network down", exitCode: fetchExit)
            }
            if GitInvocation.subcommand(of: request) == "remote" { return CommandResult(standardOutput: remotes) }
            if GitInvocation.subcommand(of: request) == "for-each-ref" { return CommandResult(standardOutput: "") }
            if arguments.contains("symbolic-ref") {
                return hasDefault
                    ? CommandResult(standardOutput: "\(remotes.split(separator: "\n").first ?? "origin")/main\n")
                    : CommandResult(standardOutput: "", exitCode: 1)
            }
            if arguments.contains("rev-parse") { return CommandResult(standardOutput: "", exitCode: 1) }
            log.add(arguments.dropFirst(GitInvocation.writeSafetyArguments.count).joined(separator: " "))
            return CommandResult(standardOutput: "", standardError: switchExit == 0 ? "" : "fatal: failed", exitCode: switchExit)
        }
        let dependencies = StartTaskRunnerDependencies(
            git: GitActionService(runnerFactory: { _ in commands }, inheritedEnvironment: [:]),
            queries: GitRepositoryQueries(runner: commands, limiter: AsyncSemaphore(limit: 2)),
            startTimer: { note in
                log.add("timer:\(note)")
                return timer
            },
            markStarted: { _ in
                log.add("mark")
                return mark
            })
        return StartTaskRunner(dependencies: dependencies, remoteOverrides: overrides)
    }

    @Test func runsEnabledStepsInOrderAndReturnsTheLaunch() async {
        let log = CallLog()
        let result = await runner(log: log).run(plan())
        #expect(
            log.entries == [
                "fetch", "switch --quiet --no-track -c feature/abc-5-add-export --end-of-options origin/main",
                "timer:ABC-5 Add export (https://example.com/5)", "mark",
            ])
        #expect(result.results.map(\.step) == [.createBranch, .startTimer, .markStarted, .openClaude])
        #expect(result.results.allSatisfy { $0.outcome == .succeeded })
        #expect(result.launch == StartTaskLaunch(directory: "/work/app", modelId: nil, prompt: plan().prompt))
    }

    @Test func worktreeModeLaunchesInTheNewFolder() async {
        let log = CallLog()
        let result = await runner(log: log).run(plan(useWorktree: true))
        let expected = "/work/app-worktrees/feature-abc-5-add-export"
        #expect(log.entries.contains("worktree add --no-track -b feature/abc-5-add-export --end-of-options \(expected) origin/main"))
        #expect(result.launch?.directory == expected)
    }

    @Test func disabledStepsAreSkipped() async {
        let log = CallLog()
        var disabled = plan()
        disabled.setEnabled(false, for: .createBranch)
        disabled.setEnabled(false, for: .markStarted)
        let result = await runner(log: log).run(disabled)
        #expect(log.entries == ["timer:ABC-5 Add export (https://example.com/5)"])
        #expect(result.outcome(of: .createBranch) == .skipped)
        #expect(result.outcome(of: .markStarted) == .skipped)
        #expect(result.launch?.directory == "/work/app")
    }

    @Test func aFailedGitStepStopsEverythingAfterIt() async {
        let log = CallLog()
        let result = await runner(log: log, fetchExit: 1).run(plan())
        #expect(log.entries == ["fetch"])
        #expect(result.outcome(of: .createBranch) == .failed("network down"))
        #expect(result.outcome(of: .startTimer) == .skipped)
        #expect(result.outcome(of: .markStarted) == .skipped)
        #expect(result.outcome(of: .openClaude) == .skipped)
        #expect(result.launch == nil)
    }

    @Test func aMissingDefaultBranchFailsTheGitStep() async {
        let result = await runner(log: CallLog(), hasDefault: false).run(plan())
        #expect(result.outcome(of: .createBranch) == .failed("The default branch of origin could not be found."))
        #expect(result.launch == nil)
    }

    @Test func aForkWithOnlyAnUpstreamRemoteIsFetchedAndBranchedFromIt() async {
        let log = CallLog()
        let result = await runner(log: log, remotes: "upstream\n").run(plan())
        #expect(log.entries.first == "fetch")
        #expect(log.entries.contains("switch --quiet --no-track -c feature/abc-5-add-export --end-of-options upstream/main"))
        #expect(result.outcome(of: .createBranch) == .succeeded)
    }

    @Test func aRepositoryOverrideChoosesTheRemote() async {
        let log = CallLog()
        let overrides = ["/work/app": GitRemoteOverride(remote: "upstream")]
        let result = await runner(log: log, remotes: "upstream\norigin\n", overrides: overrides).run(plan())
        #expect(log.entries.contains("switch --quiet --no-track -c feature/abc-5-add-export --end-of-options upstream/main"))
        #expect(result.outcome(of: .createBranch) == .succeeded)
    }

    @Test func noRemoteFailsTheGitStepWithoutFetching() async {
        let log = CallLog()
        let result = await runner(log: log, remotes: "").run(plan())
        #expect(log.entries.isEmpty)
        #expect(result.outcome(of: .createBranch) == .failed(GitRemoteError.noRemote.message))
    }

    @Test func severalRemotesWithoutOriginAreNotGuessed() async {
        let log = CallLog()
        let result = await runner(log: log, remotes: "alpha\nbeta\n").run(plan())
        #expect(log.entries.isEmpty)
        #expect(result.outcome(of: .createBranch) == .failed(GitRemoteError.ambiguousRemote(["alpha", "beta"]).message))
    }

    @Test func aFailedSwitchStopsTheRest() async {
        let log = CallLog()
        let result = await runner(log: log, switchExit: 128).run(plan())
        #expect(result.outcome(of: .createBranch) == .failed("fatal: failed"))
        #expect(!log.entries.contains { $0.hasPrefix("timer") })
    }

    @Test func aFailedTimerOrMarkDoesNotStopTheRest() async {
        let log = CallLog()
        let result = await runner(log: log, timer: .failed("timer offline"), mark: .failed("no access")).run(plan())
        #expect(result.outcome(of: .startTimer) == .failed("timer offline"))
        #expect(result.outcome(of: .markStarted) == .failed("no access"))
        #expect(result.outcome(of: .openClaude) == .succeeded)
        #expect(result.launch != nil)
    }

    @Test func blockedPlansRunNothing() async {
        let log = CallLog()
        let result = await runner(log: log).run(plan(trust: .needsApproval))
        #expect(log.entries.isEmpty)
        #expect(result.refusal == "Approve this repository first to run git actions.")
        #expect(result.results.allSatisfy { $0.outcome == .skipped })
        #expect(result.launch == nil)
    }

    @Test func invalidModelIdFailsOnlyTheOpenStep() async {
        var invalid = plan()
        invalid.modelId = "bad model"
        let result = await runner(log: CallLog()).run(invalid)
        #expect(result.outcome(of: .openClaude) == .failed(TerminalLaunchError.invalidModelId("bad model").message))
        #expect(result.launch == nil)
    }
}
