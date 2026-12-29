import Foundation
import Testing

@testable import BethCore

private struct PullFailingRunner: CommandRunner {
    let timeout: TimeInterval
    let startsRebase: Bool

    func run(_ request: CommandRequest) async throws -> CommandResult {
        let base = IsolatedGitRunner(timeout: timeout)
        guard request.arguments.contains("pull") else { return try await base.run(request) }
        guard startsRebase else {
            return CommandResult(standardOutput: "", standardError: "fatal: unable to access: Could not resolve host", exitCode: 128)
        }
        let rebase = CommandRequest(executable: request.executable, arguments: ["rebase", "topic"], workingDirectory: request.workingDirectory)
        _ = try await base.run(rebase)
        throw CommandRunnerError.timedOut
    }
}

@Suite(.usesPipes)
@MainActor
struct ProjectsGitViewRepositoryTests {
    private func store(startsRebase: Bool) -> GitActionsStore {
        let service = GitActionService(
            runnerFactory: { PullFailingRunner(timeout: $0, startsRebase: startsRebase) }, inheritedEnvironment: [:])
        return GitActionsStore(
            service: service, queries: GitRepositoryQueries(runner: IsolatedGitRunner(timeout: 30), limiter: AsyncSemaphore(limit: 2)),
            onChanged: { _ in })
    }

    private func divergedRepository(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Topic", file: "file.txt", text: "topic\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "file.txt", text: "main\n", in: path)
        return path
    }

    @Test func pullAndStashAreBlockedWhileAnOperationIsInProgress() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        let actions = store(startsRebase: false)
        let repository = await workspace.repositoryModel(at: path)
        #expect(actions.isOperationInProgress(in: repository))
        await actions.loadDetails(for: repository)
        #expect(actions.isOperationInProgress(in: repository))
        try await workspace.git(["merge", "--abort"], in: path)
        await actions.loadDetails(for: repository)
        #expect(!actions.isOperationInProgress(in: repository))
    }

    @Test func theRowMenuKnowsAboutAnOperationFromTheScanAlone() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        let scanned = await workspace.repositoryModel(at: path)
        #expect(scanned.operation == .merge)
        try await workspace.git(["merge", "--abort"], in: path)
        #expect(store(startsRebase: false).isOperationInProgress(in: scanned))
        #expect(await workspace.repositoryModel(at: path).operation == nil)
    }

    @Test func networkLossDuringPullRebaseLeavesTheRepositoryUntouched() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await divergedRepository(workspace)
        let actions = store(startsRebase: false)
        await actions.run(.pullRebase, in: await workspace.repositoryModel(at: path))
        guard case .failed(let failure) = actions.report?.outcome else {
            Issue.record("expected a failure")
            return
        }
        #expect(failure.summary == "Git could not reach the remote. Check your network connection.")
        let rescanned = await workspace.repositoryModel(at: path)
        #expect(!rescanned.isDirty)
        #expect(rescanned.currentBranch == "main")
        #expect(!actions.isOperationInProgress(in: rescanned))
    }

    @Test func aStoppedPullRebaseIsShownAfterRescanAndCanBeAborted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await divergedRepository(workspace)
        let actions = store(startsRebase: true)
        await actions.run(.pullRebase, in: await workspace.repositoryModel(at: path))
        guard case .failed(let failure) = actions.report?.outcome else {
            Issue.record("expected a failure")
            return
        }
        #expect(failure.summary == "Git took too long and was stopped.")
        let rescanned = await workspace.repositoryModel(at: path)
        await actions.loadDetails(for: rescanned)
        #expect(actions.details?.operation == .rebase)
        #expect(actions.details?.unmerged.map(\.path) == ["file.txt"])
        await actions.confirmAbort(GitAbortRequest(path: path, operation: .rebase), in: rescanned)
        #expect(!actions.isOperationInProgress(in: rescanned))
        #expect(try workspace.read("file.txt", in: path) == "main\n")
    }
}
