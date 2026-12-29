import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct OperationStateTests {
    private func conflictedRebase(_ workspace: GitTestWorkspace, arguments: [String] = []) async throws -> String {
        let path = try await workspace.committedRepository()
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Topic", file: "a.txt", text: "topic\n", in: path)
        try await workspace.commit("Later", file: "b.txt", text: "b\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "a.txt", text: "main\n", in: path)
        try await workspace.git(["checkout", "topic"], in: path)
        try await workspace.git(["rebase"] + arguments + ["main"], in: path, allowFailure: true)
        try workspace.write("resolved\n", to: "a.txt", in: path)
        try await workspace.git(["add", "a.txt"], in: path)
        return path
    }

    private func conflictedCherryPick(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await conflictedRebase(workspace)
        try await workspace.git(["rebase", "--abort"], in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.git(["cherry-pick", "topic~1", "topic"], in: path, allowFailure: true)
        try workspace.write("resolved\n", to: "a.txt", in: path)
        try await workspace.git(["add", "a.txt"], in: path)
        return path
    }

    private func perform(_ action: GitAction, _ workspace: GitTestWorkspace, in path: String) async -> GitActionOutcome {
        let repository = await workspace.riskReader().read(path: path)
        return await workspace.service.perform(action, in: repository, confirmation: .abort)
    }

    private func isRefused(_ outcome: GitActionOutcome) -> Bool {
        if case .refused = outcome { true } else { false }
    }

    private func append(_ line: String, to file: String, in path: String) throws {
        let url = URL(fileURLWithPath: path + "/.git/" + file)
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try Data((text + line + "\n").utf8).write(to: url)
    }

    @Test(arguments: [[], ["--apply"], ["--autostash"]])
    func anOrdinaryRebaseContinues(arguments: [String]) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace, arguments: arguments)
        let outcome = await perform(.continueOperation(.rebase), workspace, in: path)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.read("b.txt", in: path) == "b\n")
    }

    @Test func anOrdinaryCherryPickContinues() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedCherryPick(workspace)
        let outcome = await perform(.continueOperation(.cherryPick), workspace, in: path)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
    }

    @Test(arguments: [
        "exec touch marker", "x touch marker", "reword 1111111", "edit 1111111", "squash 1111111", "fixup 1111111", "break", "label a",
        "reset a", "merge a", "update-ref refs/heads/a", "revert 1111111",
    ])
    func aPlantedRebaseStepIsRefused(line: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        try append(line, to: "rebase-merge/git-rebase-todo", in: path)
        #expect(isRefused(await perform(.continueOperation(.rebase), workspace, in: path)))
        #expect(!FileManager.default.fileExists(atPath: path + "/marker"))
    }

    @Test(arguments: ["rebase-merge/strategy", "rebase-merge/strategy_opts", "rebase-merge/something-new"])
    func aPlantedRebaseStateFileIsRefused(file: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        try append("x/evil", to: file, in: path)
        #expect(isRefused(await perform(.continueOperation(.rebase), workspace, in: path)))
    }

    @Test func aLinkedStateFileIsRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        let todo = path + "/.git/rebase-merge/git-rebase-todo"
        try FileManager.default.moveItem(atPath: todo, toPath: workspace.directory("todo"))
        try FileManager.default.createSymbolicLink(atPath: todo, withDestinationPath: workspace.directory("todo"))
        #expect(isRefused(await perform(.continueOperation(.rebase), workspace, in: path)))
    }

    @Test(arguments: [
        ("sequencer/opts", "[options]\n\tstrategy = x/evil"), ("sequencer/opts", "[options]\n\tstrategy-option = x"),
        ("sequencer/opts", "[core]\n\teditor = x"), ("sequencer/todo", "exec touch marker"),
    ])
    func aPlantedSequencerStateIsRefused(file: String, line: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedCherryPick(workspace)
        try append(line, to: file, in: path)
        #expect(isRefused(await perform(.continueOperation(.cherryPick), workspace, in: path)))
        #expect(!FileManager.default.fileExists(atPath: path + "/marker"))
    }

    private func hostileUntrackedRepository(_ workspace: GitTestWorkspace, in path: String, marker: String) async throws -> String {
        let library = try await workspace.committedRepository("library")
        try await workspace.git(["clone", library, "sub"], in: path)
        try await workspace.git(["config", "filter.x.clean", "touch '\(marker)'; cat"], in: path + "/sub")
        try workspace.write("*.txt filter=x\n", to: ".gitattributes", in: path + "/sub")
        try await Task.sleep(for: .seconds(1.1))
        try workspace.write("b\n", to: "a.txt", in: path + "/sub")
        return try await workspace.git(["rev-parse", "HEAD"], in: path + "/sub").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func gitlinkCommit(_ workspace: GitTestWorkspace, commit: String, in path: String) async throws -> String {
        let index = ["update-index", "--add", "--cacheinfo", "160000,\(commit),sub"]
        try await workspace.git(index, in: path)
        let tree = try await workspace.git(["write-tree"], in: path).trimmingCharacters(in: .whitespacesAndNewlines)
        try await workspace.git(["update-index", "--force-remove", "sub"], in: path)
        let link = try await workspace.git(["commit-tree", tree, "-p", "HEAD", "-m", "Link"], in: path)
        return link.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @Test func aStepThatBringsInAHostileGitlinkIsRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        let marker = workspace.directory("marker")
        let nested = try await hostileUntrackedRepository(workspace, in: path, marker: marker)
        let link = try await gitlinkCommit(workspace, commit: nested, in: path)
        try append("pick \(link) Link", to: "rebase-merge/git-rebase-todo", in: path)
        try? FileManager.default.removeItem(atPath: marker)
        #expect(isRefused(await perform(.continueOperation(.rebase), workspace, in: path)))
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test(arguments: [GitAction.abortOperation(.rebase), .continueOperation(.rebase)])
    func anAutostashWithAHostileGitlinkIsRefused(action: GitAction) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        let marker = workspace.directory("marker")
        let nested = try await hostileUntrackedRepository(workspace, in: path, marker: marker)
        let link = try await gitlinkCommit(workspace, commit: nested, in: path)
        try append(link, to: "rebase-merge/autostash", in: path)
        try? FileManager.default.removeItem(atPath: marker)
        #expect(isRefused(await perform(action, workspace, in: path)))
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    private struct GlobalConfigRunner: CommandRunner {
        let config: String

        func run(_ request: CommandRequest) async throws -> CommandResult {
            var configured = request
            configured.environmentOverrides["GIT_CONFIG_GLOBAL"] = config
            return try await IsolatedGitRunner(timeout: 60).run(configured)
        }
    }

    @Test(arguments: [(GitAction.pull, "merge", false), (.pull, "merge", true), (.pullRebase, "rebase", false), (.pullRebase, "rebase", true)])
    func aPullNeverAppliesAnAutostash(action: GitAction, section: String, isGlobal: Bool) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.commit("Other", file: "g.txt", text: "g\n", in: path)
        let origin = try await workspace.makeBareOrigin()
        try await workspace.git(["remote", "add", "origin", origin], in: path)
        try await workspace.git(["push", "-u", "origin", "main"], in: path)
        let marker = workspace.directory("marker")
        let nested = try await hostileUntrackedRepository(workspace, in: path, marker: marker)
        let link = try await gitlinkCommit(workspace, commit: nested, in: path)
        try await workspace.git(["push", "origin", "\(link):refs/heads/main"], in: path)
        try workspace.write("dirty\n", to: "g.txt", in: path)
        var service = workspace.service
        let config = workspace.directory("global")
        try Data().write(to: URL(fileURLWithPath: config))
        if isGlobal {
            try await workspace.git(["config", "-f", config, "\(section).autoStash", "true"], in: path)
            service = GitActionService(runnerFactory: { _ in GlobalConfigRunner(config: config) }, inheritedEnvironment: [:])
        } else {
            try await workspace.git(["config", "\(section).autoStash", "true"], in: path)
        }
        try? FileManager.default.removeItem(atPath: marker)
        let repository = await workspace.riskReader().read(path: path)
        _ = await service.perform(action, in: repository, confirmation: .abort)
        #expect(!FileManager.default.fileExists(atPath: marker))
    }
}
