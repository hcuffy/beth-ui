import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct RepositoryRiskTests {
    private func repository(_ workspace: GitTestWorkspace, _ name: String = "work") async throws -> String {
        let path = try await workspace.makeRepository(name)
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        return path
    }

    private func reader(_ approvals: any RepositoryApprovals = NoRepositoryApprovals()) -> GitRepositoryReader {
        GitRepositoryReader(runner: IsolatedGitRunner(timeout: 60), approvals: approvals, limiter: AsyncSemaphore(limit: 2))
    }

    private func writeHook(_ text: String, at path: String, permissions: Int = 0o755) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
    }

    private func partialClone(_ workspace: GitTestWorkspace, marker: String) async throws -> String {
        let path = try await repository(workspace)
        let missing = String(repeating: "1", count: 40)
        try Data("\(missing)\n".utf8).write(to: URL(fileURLWithPath: path + "/.git/refs/heads/missing"))
        for (key, value) in [
            ("core.repositoryformatversion", "1"), ("extensions.partialClone", "origin"), ("remote.origin.promisor", "true"),
            ("remote.origin.url", "ssh://example.com/repo.git"), ("core.sshCommand", "touch '\(marker)'; false"),
        ] {
            try await workspace.git(["config", key, value], in: path)
        }
        return path
    }

    @Test func scanningAPartialCloneNeverRunsItsSshCommand() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let marker = workspace.directory("marker")
        let path = try await partialClone(workspace, marker: marker)
        let scanner = ProjectScanner(runner: IsolatedGitRunner(timeout: 60))
        let result = await scanner.scan(folderPath: workspace.root.path)
        let scanned = try #require(result.repositories.first { $0.path.hasSuffix("/work") })
        #expect(scanned.trust == .needsApproval)
        #expect(scanned.errorMessage == nil)
        #expect(scanned.branches.map(\.name).contains("missing"))
        #expect(scanned.branches.allSatisfy { $0.lastCommitDate == nil })
        #expect(!FileManager.default.fileExists(atPath: marker))
        try await workspace.git(["for-each-ref", "--format=%(committerdate:unix)", "refs/heads"], in: path, allowFailure: true)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    @Test func readRequestsNeverFetchAMissingObject() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let marker = workspace.directory("marker")
        let path = try await partialClone(workspace, marker: marker)
        let request = GitInvocation.request(["cat-file", "-p", String(repeating: "1", count: 40)], path: path)
        _ = try await IsolatedGitRunner(timeout: 60).run(request)
        #expect(!FileManager.default.fileExists(atPath: marker))
        #expect(request.environmentOverrides["GIT_NO_LAZY_FETCH"] == "1")
        #expect(request.environmentOverrides["GIT_ALLOW_PROTOCOL"] == "none")
        #expect(GitInvocation.userRequest(["fetch"], path: path, inherited: [:]).environmentOverrides["GIT_ALLOW_PROTOCOL"] == nil)
    }

    @Test(arguments: [
        ("http.sslVerify", "false"), ("http.curloptResolve", "example.com:443:127.0.0.1"), ("http.extraHeader", "X-Test: 1"),
        ("remote.origin.proxy", "http://example.com"), ("http.https://example.com/.sslCAInfo", "/tmp/ca"), ("http.cookieFile", "/tmp/c"),
        ("http.sslKey", "/tmp/k"), ("http.sslCert", "/tmp/k"), ("http.sslCAPath", "/tmp/k"),
    ])
    func hostileTransportSettingsNeedApproval(key: String, value: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repository(workspace)
        #expect(await reader().risk(path: path) == nil)
        try await workspace.git(["config", key, value], in: path)
        #expect(await reader().read(path: path).trust == .needsApproval)
        #expect(await workspace.service.writeRefusal(path: path) != nil)
    }

    @Test func executableHooksNeedApprovalAndTheirContentIsFingerprinted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repository(workspace)
        let hook = path + "/.git/hooks/post-checkout"
        try writeHook("#!/bin/sh\n", at: hook, permissions: 0o644)
        #expect(await reader().risk(path: path) == nil)
        try writeHook("#!/bin/sh\n", at: hook)
        let first = try #require(await reader().risk(path: path))
        #expect(first.findings.map(\.title) == ["Executable hook post-checkout"])
        #expect(await reader().read(path: path).trust == .needsApproval)
        let service = try await workspace.approvedService(for: path)
        #expect(await service.writeRefusal(path: path) == nil)
        try writeHook("#!/bin/sh\necho changed\n", at: hook)
        #expect(await reader().risk(path: path)?.fingerprint != first.fingerprint)
        #expect(await service.writeRefusal(path: path) != nil)
    }

    @Test func aRelativeGlobalStyleHooksFolderInsideTheRepositoryIsProbed() {
        let location = RepositoryHooksLocation(
            repositoryPath: "/work/app", commonDirectory: "/work/app/.git",
            configured: GitConfigEntry(scope: "global", key: "core.hooksPath", value: ".githooks"))
        #expect(location.directory == "/work/app/.githooks")
        let outside = RepositoryHooksLocation(
            repositoryPath: "/work/app", commonDirectory: "/work/app/.git",
            configured: GitConfigEntry(scope: "global", key: "core.hooksPath", value: "/home/user/hooks"))
        #expect(outside.directory == nil)
    }

    private func repositoryWithSubmodule(_ workspace: GitTestWorkspace) async throws -> String {
        let library = try await repository(workspace, "library")
        let path = try await repository(workspace)
        try await workspace.git(["-c", "protocol.file.allow=always", "submodule", "add", library, "sub"], in: path)
        try await workspace.git(["commit", "-m", "Add submodule"], in: path)
        return path
    }

    @Test func anOrdinarySubmoduleStaysTrusted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithSubmodule(workspace)
        #expect(await reader().risk(path: path) == nil)
    }

    @Test func aPlantedNestedFilterNeverRunsWithoutApproval() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithSubmodule(workspace)
        let repository = await reader().read(path: path)
        #expect(repository.trust == .trusted)
        let marker = workspace.directory("marker")
        let nested = path + "/sub"
        try await workspace.git(["config", "filter.x.clean", "touch '\(marker)'; cat"], in: nested)
        try workspace.write("*.txt filter=x\n", to: ".gitattributes", in: nested)
        try workspace.write("b\n", to: "a.txt", in: nested)
        try await workspace.git(["config", "submodule.sub.ignore", "none"], in: path, allowFailure: true)
        _ = await workspace.queries.resetImpact(path: path, target: "HEAD")
        #expect(!FileManager.default.fileExists(atPath: marker))
        for action in [GitAction.stash(StashRequest()), .resetHard(target: "HEAD")] {
            guard case .refused = await workspace.service.perform(action, in: repository) else { throw GitTestError(message: "ran") }
        }
        #expect(!FileManager.default.fileExists(atPath: marker))
        let risk = try #require(await reader().risk(path: path))
        #expect(risk.findings.contains { $0.title == "sub: filter.x.clean" })
        try await workspace.git(["diff", "HEAD"], in: path)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    @Test func approvalIsRefusedWhenTheSettingsChangedSinceTheyWereShown() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repository(workspace)
        try await workspace.git(["config", "core.sshCommand", "ssh"], in: path)
        let suiteName = "beth-approvals-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let approvals = UserDefaultsRepositoryApprovals(suiteName: suiteName)
        let shown = try #require(await reader(approvals).risk(path: path))
        try await workspace.git(["config", "core.sshCommand", "other"], in: path)
        #expect(await reader(approvals).approve(path: path, fingerprint: shown.fingerprint) == false)
        #expect(await reader(approvals).read(path: path).trust == .needsApproval)
        let current = try #require(await reader(approvals).risk(path: path))
        #expect(await reader(approvals).approve(path: path, fingerprint: current.fingerprint))
        #expect(await reader(approvals).read(path: path).trust == .approved)
    }

    @Test func findingsHideHeaderValuesAndUrlPasswords() {
        let header = RepositoryRiskFinding.config(GitConfigEntry(scope: "local", key: "http.extraheader", value: "secret"), location: "")
        #expect(!header.detail.contains("secret"))
        let proxy = RepositoryRiskFinding.config(
            GitConfigEntry(scope: "local", key: "http.proxy", value: "http://user:test-token@example.com"), location: "")
        #expect(!proxy.detail.contains("test-token"))
        #expect(proxy.detail.contains("example.com"))
    }
}
