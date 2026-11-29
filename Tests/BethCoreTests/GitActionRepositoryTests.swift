import Foundation
import Testing

@testable import BethCore

struct GitActionRepositoryTests {
    private func pairedRepositories(_ workspace: GitTestWorkspace) throws -> (origin: String, first: String) {
        let origin = try workspace.makeBareOrigin()
        let first = try workspace.makeRepository("first")
        try workspace.commit("One", file: "a.txt", text: "one\n", in: first)
        try workspace.git(["remote", "add", "origin", origin], in: first)
        try workspace.git(["push", "-u", "origin", "main"], in: first)
        return (origin, first)
    }

    @Test func pullFastForwardsFromABareOrigin() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, first) = try pairedRepositories(workspace)
        let second = workspace.directory("second")
        try workspace.git(["clone", origin, second], in: workspace.root.path)
        try workspace.commit("Two", file: "b.txt", text: "two\n", in: second)
        try workspace.git(["push"], in: second)
        let repository = await workspace.repositoryModel(at: first)
        let outcome = await workspace.service.perform(.pull, in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.read("b.txt", in: first) == "two\n")
    }

    @Test func pullThatCannotFastForwardFailsWithGitsMessage() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, first) = try pairedRepositories(workspace)
        let second = workspace.directory("second")
        try workspace.git(["clone", origin, second], in: workspace.root.path)
        try workspace.commit("Remote", file: "r.txt", text: "r\n", in: second)
        try workspace.git(["push"], in: second)
        try workspace.commit("Local", file: "l.txt", text: "l\n", in: first)
        let outcome = await workspace.service.perform(.pull, in: await workspace.repositoryModel(at: first))
        guard case .failed(let failure) = outcome else { throw GitTestError(message: "expected failure, got \(outcome)") }
        #expect(!failure.message.isEmpty && !failure.needsCredentials)
    }

    @Test func pushToOriginSetsTheUpstreamAndPreviewListsCommits() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try workspace.makeBareOrigin()
        let repositoryPath = try workspace.makeRepository("work")
        try workspace.commit("Initial", file: "a.txt", text: "a\n", in: repositoryPath)
        try workspace.git(["remote", "add", "origin", origin], in: repositoryPath)
        let preview = await workspace.queries.commitsToPush(path: repositoryPath, hasUpstream: false)
        #expect(preview.map(\.subject) == ["Initial"])
        let repository = await workspace.repositoryModel(at: repositoryPath)
        #expect(repository.aheadBehind == nil)
        let outcome = await workspace.service.perform(.pushToOrigin(branch: repository.currentBranch), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.git(["log", "--format=%s", "main"], in: origin) == "Initial\n")
        try workspace.commit("Second", file: "a.txt", text: "a2\n", in: repositoryPath)
        let updated = await workspace.repositoryModel(at: repositoryPath)
        #expect(updated.aheadBehind == AheadBehind(ahead: 1, behind: 0))
        #expect(await workspace.queries.commitsToPush(path: repositoryPath, hasUpstream: true).map(\.subject) == ["Second"])
        guard case .succeeded = await workspace.service.perform(.push, in: updated) else { throw GitTestError(message: "push failed") }
    }

    @Test func stashPushListPopAndDrop() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try workspace.makeRepository("work")
        try workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        try workspace.write("changed\n", to: "a.txt", in: path)
        try workspace.write("new\n", to: "untracked.txt", in: path)
        let repository = await workspace.repositoryModel(at: path)
        let request = StashRequest(message: "my work", includesUntracked: true)
        guard case .succeeded = await workspace.service.perform(.stash(request), in: repository) else { throw GitTestError(message: "stash failed") }
        #expect(try workspace.read("a.txt", in: path) == "a\n")
        #expect(!FileManager.default.fileExists(atPath: path + "/untracked.txt"))
        let entries = await workspace.queries.stashes(path: path)
        #expect(entries.count == 1 && entries[0].message.contains("my work"))
        guard case .succeeded = await workspace.service.perform(.stashPop(index: 0), in: repository) else {
            throw GitTestError(message: "pop failed")
        }
        #expect(try workspace.read("a.txt", in: path) == "changed\n")
        #expect(await workspace.queries.stashes(path: path).isEmpty)
        _ = await workspace.service.perform(.stash(StashRequest()), in: repository)
        guard case .succeeded = await workspace.service.perform(.stashApply(index: 0), in: repository) else {
            throw GitTestError(message: "apply failed")
        }
        #expect(await workspace.queries.stashes(path: path).count == 1)
        guard case .succeeded = await workspace.service.perform(.stashDrop(index: 0), in: repository) else {
            throw GitTestError(message: "drop failed")
        }
        #expect(await workspace.queries.stashes(path: path).isEmpty)
    }

    @Test func resetSoftKeepsChangesStagedAndHardDropsThem() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try workspace.makeRepository("work")
        try workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try workspace.commit("Two", file: "a.txt", text: "2\n", in: path)
        try workspace.commit("Three", file: "a.txt", text: "3\n", in: path)
        let commits = await workspace.queries.recentCommits(path: path)
        #expect(commits.map(\.subject) == ["Three", "Two", "One"])
        let repository = await workspace.repositoryModel(at: path)
        guard case .succeeded = await workspace.service.perform(.resetSoft(target: commits[2].hash), in: repository) else {
            throw GitTestError(message: "soft failed")
        }
        #expect(try workspace.git(["diff", "--cached", "--name-only"], in: path) == "a.txt\n")
        #expect(try workspace.read("a.txt", in: path) == "3\n")
        try workspace.write("dirty\n", to: "a.txt", in: path)
        let impact = await workspace.queries.resetImpact(path: path, target: "HEAD")
        #expect(impact.uncommittedFiles == ["a.txt"])
        guard case .succeeded = await workspace.service.perform(.resetHard(target: "HEAD"), in: repository) else {
            throw GitTestError(message: "hard failed")
        }
        #expect(try workspace.read("a.txt", in: path) == "1\n")
        #expect(try workspace.git(["status", "--porcelain"], in: path).isEmpty)
    }

    @Test func leavingCommitsListsWhatResetRemoves() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try workspace.makeRepository("work")
        try workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try workspace.commit("Two", file: "a.txt", text: "2\n", in: path)
        #expect(await workspace.queries.leavingCommits(path: path, target: "HEAD~1").map(\.subject) == ["Two"])
        #expect(await workspace.queries.leavingCommits(path: path, target: "--evil").isEmpty)
    }

    @Test func untrustedRepositoriesAreRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try workspace.makeRepository("work")
        let untrusted = GitRepository(path: path, branches: [])
        let outcome = await workspace.service.perform(.pull, in: untrusted)
        #expect(outcome == .refused("Approve this repository first to run git actions."))
    }

    @Test func userHooksRunForTrustedRepositories() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try workspace.makeBareOrigin()
        let path = try workspace.makeRepository("work")
        try workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        try workspace.git(["remote", "add", "origin", origin], in: path)
        let hook = path + "/.git/hooks/pre-push"
        try Data("#!/bin/sh\necho hook-ran > \"\(path)/hook.txt\"\n".utf8).write(to: URL(fileURLWithPath: hook))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        let repository = await workspace.repositoryModel(at: path)
        _ = await workspace.service.perform(.pushToOrigin(branch: "main"), in: repository)
        #expect(FileManager.default.fileExists(atPath: path + "/hook.txt"))
    }
}
