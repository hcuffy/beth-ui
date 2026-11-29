import BethCore
import Foundation
import Synchronization
import Testing

struct GitInvocationTests {
    private func reader(log: RequestLog, configOutput: String, approvals: any RepositoryApprovals = NoRepositoryApprovals()) -> GitRepositoryReader {
        let runner = FakeCommandRunner { request in
            log.record(request)
            switch GitInvocation.subcommand(of: request) {
            case "config": return CommandResult(standardOutput: configOutput, exitCode: configOutput.isEmpty ? 1 : 0)
            case "status": return CommandResult(standardOutput: GitFixtures.cleanStatus)
            case "for-each-ref": return CommandResult(standardOutput: GitFixtures.branches)
            default: return CommandResult(standardOutput: GitFixtures.worktrees)
            }
        }
        return GitRepositoryReader(runner: runner, approvals: approvals, limiter: AsyncSemaphore(limit: 8))
    }

    @Test func requestCarriesSafetyConfigAndEnvironment() {
        let request = GitInvocation.request(["status", "--porcelain=v2"], path: "/work/alpha")
        #expect(
            request.arguments == [
                "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "core.pager=cat", "--no-optional-locks", "status",
                "--porcelain=v2",
            ])
        #expect(request.executable == "/usr/bin/git")
        #expect(request.workingDirectory == "/work/alpha")
        #expect(request.environmentOverrides["GIT_OPTIONAL_LOCKS"] == "0")
        #expect(request.environmentOverrides["GIT_TERMINAL_PROMPT"] == "0")
        #expect(request.environmentOverrides["GIT_CONFIG_NOSYSTEM"] == nil)
        #expect(GitInvocation.subcommand(of: request) == "status")
    }

    @Test func probeReadsAllScopesAndStatusIgnoresSubmodules() {
        #expect(GitInvocation.configProbeArguments == ["config", "--show-scope", "--get-regexp", GitInvocation.configProbePattern])
        #expect(!GitInvocation.configProbeArguments.contains("--local"))
        #expect(GitInvocation.statusArguments == ["status", "--porcelain=v2", "--branch", "--ignore-submodules=all"])
    }

    @Test func probeDecisionDependsOnScope() throws {
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\tfilter.x.clean /x\n")) != nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "worktree\tfilter.x.clean /x\n")) != nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "worktree\tinclude.path /x\n")) != nil)
        #expect(
            try GitInvocation.configProbe(
                from: CommandResult(standardOutput: "global\tfilter.lfs.clean git-lfs clean\nsystem\tfilter.lfs.smudge x\n")) == nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "", exitCode: 1)) == nil)
        #expect(throws: GitReadError.self) {
            try GitInvocation.configProbe(from: CommandResult(standardOutput: "", standardError: "boom", exitCode: 128))
        }
    }

    @Test func fingerprintChangesWithValuesAndIgnoresGlobalLines() throws {
        let base = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\tfilter.x.clean /a\n")))
        let withGlobal = try #require(
            try GitInvocation.configProbe(from: CommandResult(standardOutput: "global\tfilter.lfs.clean y\nlocal\tfilter.x.clean /a\n")))
        let changed = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\tfilter.x.clean /b\n")))
        #expect(base == withGlobal)
        #expect(base != changed)
    }

    @Test func localFilterSkipsStatusAndShowsBranchesOnly() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "local\tfilter.x.clean /x\n").read(path: "/work/hostile")
        #expect(repository.trust == .needsApproval)
        #expect(repository.currentBranch == "main")
        #expect(repository.branches.count == 3)
        #expect(repository.changedFileCount == 0)
        #expect(log.subcommands == ["config", "for-each-ref"])
    }

    @Test func worktreeScopedFilterAndIncludeNeedApproval() async {
        for output in ["worktree\tfilter.x.clean /x\n", "worktree\tinclude.path /x\n", "local\tincludeif.gitdir:/x/.path /y\n"] {
            let log = RequestLog()
            let repository = await reader(log: log, configOutput: output).read(path: "/work/included")
            #expect(repository.trust == .needsApproval)
            #expect(!log.subcommands.contains("status"))
        }
    }

    @Test func globalFiltersDoNotNeedApproval() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "global\tfilter.lfs.clean git-lfs clean\n").read(path: "/work/lfs")
        #expect(repository.trust == .trusted)
        #expect(log.subcommands.contains("status"))
    }

    @Test func cleanConfigRunsStatusNormally() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "").read(path: "/work/clean")
        #expect(repository.trust == .trusted)
        #expect(Set(log.subcommands) == ["config", "status", "for-each-ref", "worktree"])
        #expect(log.requests.allSatisfy { $0.arguments.starts(with: GitInvocation.safetyArguments) })
        let status = log.requests.first { GitInvocation.subcommand(of: $0) == "status" }
        #expect(status?.arguments.contains("--ignore-submodules=all") == true)
    }

    @Test func approvalIsBoundToFingerprintAndRevocable() async {
        let suiteName = "beth-approvals-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let approvals = UserDefaultsRepositoryApprovals(suiteName: suiteName)
        let hostileOutput = Mutex("local\tfilter.x.clean /x\n")
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            switch GitInvocation.subcommand(of: request) {
            case "config": return CommandResult(standardOutput: hostileOutput.withLock { $0 })
            case "status": return CommandResult(standardOutput: GitFixtures.cleanStatus)
            case "for-each-ref": return CommandResult(standardOutput: GitFixtures.branches)
            default: return CommandResult(standardOutput: GitFixtures.worktrees)
            }
        }
        let reader = GitRepositoryReader(runner: runner, approvals: approvals, limiter: AsyncSemaphore(limit: 8))
        #expect(await reader.read(path: "/work/hostile").trust == .needsApproval)
        await reader.approve(path: "/work/hostile")
        #expect(await reader.read(path: "/work/hostile").trust == .approved)
        hostileOutput.withLock { $0 = "local\tfilter.x.clean /changed\n" }
        #expect(await reader.read(path: "/work/hostile").trust == .needsApproval)
        hostileOutput.withLock { $0 = "local\tfilter.x.clean /x\n" }
        #expect(await reader.read(path: "/work/hostile").trust == .approved)
        reader.revoke(path: "/work/hostile")
        #expect(await reader.read(path: "/work/hostile").trust == .needsApproval)
    }

    @Test func sharedLimiterCapsConcurrentGitProcesses() async {
        let tracker = ConcurrencyTracker()
        let runner = FakeCommandRunner { request in
            tracker.enter()
            Thread.sleep(forTimeInterval: 0.02)
            tracker.leave()
            return GitInvocation.subcommand(of: request) == "config"
                ? CommandResult(standardOutput: "", exitCode: 1) : CommandResult(standardOutput: "")
        }
        let reader = GitRepositoryReader(runner: runner, limiter: AsyncSemaphore(limit: 2))
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<10 {
                group.addTask { _ = await reader.read(path: "/work/repo-\(index)") }
            }
        }
        #expect(tracker.maximum <= 2)
        #expect(tracker.maximum >= 1)
    }
}

final class ConcurrencyTracker: Sendable {
    private let storage = Mutex<(current: Int, maximum: Int)>((0, 0))

    var maximum: Int { storage.withLock { $0.maximum } }

    func enter() {
        storage.withLock {
            $0.current += 1
            $0.maximum = max($0.maximum, $0.current)
        }
    }

    func leave() {
        storage.withLock { $0.current -= 1 }
    }
}
