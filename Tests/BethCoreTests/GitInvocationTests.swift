import BethCore
import Foundation
import Synchronization
import Testing

@Suite(.usesPipes)
struct GitInvocationTests {
    private func reader(log: RequestLog, configOutput: String, approvals: any RepositoryApprovals = NoRepositoryApprovals()) -> GitRepositoryReader {
        let runner = FakeCommandRunner { request in
            log.record(request)
            switch GitInvocation.subcommand(of: request) {
            case "config": return CommandResult(standardOutput: configOutput, exitCode: configOutput.isEmpty ? 1 : 0)
            case "status": return CommandResult(standardOutput: GitFixtures.cleanStatus)
            case "for-each-ref": return CommandResult(standardOutput: GitFixtures.branches)
            case "rev-parse", "ls-files": return CommandResult(standardOutput: "")
            default: return CommandResult(standardOutput: GitFixtures.worktrees)
            }
        }
        return GitRepositoryReader(runner: runner, approvals: approvals, limiter: AsyncSemaphore(limit: 8))
    }

    @Test func requestCarriesSafetyConfigAndEnvironment() {
        let request = GitInvocation.request(["status", "--porcelain=v2"], path: "/work/alpha")
        #expect(
            request.arguments == [
                "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "core.pager=cat", "-c", "log.showSignature=false",
                "--no-optional-locks", "status",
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
        #expect(GitInvocation.configProbeArguments == ["config", "-z", "--show-scope", "--get-regexp", GitInvocation.configProbePattern])
        #expect(!GitInvocation.configProbeArguments.contains("--local"))
        #expect(GitInvocation.statusArguments == ["status", "--porcelain=v2", "--branch", "--ignore-submodules=all"])
    }

    @Test func probeDecisionDependsOnScope() throws {
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0filter.x.clean\n/x\0")) != nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "worktree\0filter.x.clean\n/x\0")) != nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "worktree\0include.path\n/x\0")) != nil)
        #expect(
            try GitInvocation.configProbe(
                from: CommandResult(standardOutput: "global\0filter.lfs.clean\ngit-lfs clean\0system\0filter.lfs.smudge\nx\0")) == nil)
        #expect(try GitInvocation.configProbe(from: CommandResult(standardOutput: "", exitCode: 1)) == nil)
        #expect(throws: GitReadError.self) {
            try GitInvocation.configProbe(from: CommandResult(standardOutput: "", standardError: "boom", exitCode: 128))
        }
    }

    @Test func fingerprintChangesWithValuesAndIgnoresGlobalLines() throws {
        let base = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0filter.x.clean\n/a\0")))
        let withGlobal = try #require(
            try GitInvocation.configProbe(from: CommandResult(standardOutput: "global\0filter.lfs.clean\ny\0local\0filter.x.clean\n/a\0")))
        let changed = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0filter.x.clean\n/b\0")))
        #expect(base == withGlobal)
        #expect(base != changed)
    }

    @Test func localFilterSkipsStatusAndShowsBranchesOnly() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "local\0filter.x.clean\n/x\0").read(path: "/work/hostile")
        #expect(repository.trust == .needsApproval)
        #expect(repository.currentBranch == "main")
        #expect(repository.branches.count == 3)
        #expect(repository.changedFileCount == 0)
        #expect(!log.subcommands.contains("status"))
        #expect(log.subcommands.last == "for-each-ref")
    }

    @Test func worktreeScopedFilterAndIncludeNeedApproval() async {
        for output in ["worktree\0filter.x.clean\n/x\0", "worktree\0include.path\n/x\0", "local\0includeif.gitdir:/x/.path\n/y\0"] {
            let log = RequestLog()
            let repository = await reader(log: log, configOutput: output).read(path: "/work/included")
            #expect(repository.trust == .needsApproval)
            #expect(!log.subcommands.contains("status"))
        }
    }

    @Test func globalFiltersDoNotNeedApproval() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "global\0filter.lfs.clean\ngit-lfs clean\0").read(path: "/work/lfs")
        #expect(repository.trust == .trusted)
        #expect(log.subcommands.contains("status"))
    }

    @Test func cleanConfigRunsStatusNormally() async {
        let log = RequestLog()
        let repository = await reader(log: log, configOutput: "").read(path: "/work/clean")
        #expect(repository.trust == .trusted)
        #expect(Set(log.subcommands) == ["config", "rev-parse", "ls-files", "status", "for-each-ref", "worktree"])
        #expect(log.requests.allSatisfy { $0.arguments.starts(with: GitInvocation.safetyArguments) })
        let status = log.requests.first { GitInvocation.subcommand(of: $0) == "status" }
        #expect(status?.arguments.contains("--ignore-submodules=all") == true)
    }

    @Test func approvalIsBoundToFingerprintAndRevocable() async {
        let suiteName = "beth-approvals-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let approvals = UserDefaultsRepositoryApprovals(suiteName: suiteName)
        let hostileOutput = Mutex("local\0filter.x.clean\n/x\0")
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
        #expect(await reader.approve(path: "/work/hostile", fingerprint: await reader.risk(path: "/work/hostile")?.fingerprint ?? ""))
        #expect(await reader.read(path: "/work/hostile").trust == .approved)
        hostileOutput.withLock { $0 = "local\0filter.x.clean\n/changed\0" }
        #expect(await reader.read(path: "/work/hostile").trust == .needsApproval)
        hostileOutput.withLock { $0 = "local\0filter.x.clean\n/x\0" }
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

    @Test(arguments: ["core.worktree", "submodule.recurse"])
    func theProbeCoversWorktreeAndRecurse(key: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        #expect(await workspace.service.writeRefusal(path: path) == nil)
        try await workspace.git(["config", key, key == "core.worktree" ? path : "true"], in: path)
        #expect(await workspace.service.writeRefusal(path: path) != nil)
    }

    @Test func writesNeverRecurseIntoSubmodules() {
        let request = GitInvocation.userRequest(["reset", "--hard"], path: "/work/alpha", inherited: [:])
        #expect(request.arguments.contains("submodule.recurse=false"))
        #expect(request.arguments.suffix(2) == ["reset", "--hard"])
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
