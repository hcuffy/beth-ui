import Foundation
import Testing

@testable import BethCore

extension GitTestWorkspace {
    func committedRepository(_ name: String = "work") async throws -> String {
        let path = try await makeRepository(name)
        try await commit("Initial", file: "a.txt", text: "a\n", in: path)
        return path
    }

    func riskReader(_ approvals: any RepositoryApprovals = NoRepositoryApprovals()) -> GitRepositoryReader {
        GitRepositoryReader(runner: IsolatedGitRunner(timeout: 60), approvals: approvals, limiter: AsyncSemaphore(limit: 2))
    }
}

@Suite(.usesPipes)
struct RepositoryRiskTests {
    private func writeHook(_ text: String, at path: String, permissions: Int = 0o755) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
    }

    private func partialClone(_ workspace: GitTestWorkspace, marker: String) async throws -> String {
        let path = try await workspace.committedRepository()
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
        let path = try await workspace.committedRepository()
        #expect(await workspace.riskReader().risk(path: path) == nil)
        try await workspace.git(["config", key, value], in: path)
        #expect(await workspace.riskReader().read(path: path).trust == .needsApproval)
        #expect(await workspace.service.writeRefusal(path: path) != nil)
    }

    @Test func executableHooksNeedApprovalAndTheirContentIsFingerprinted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        let hook = path + "/.git/hooks/post-checkout"
        try writeHook("#!/bin/sh\n", at: hook, permissions: 0o644)
        #expect(await workspace.riskReader().risk(path: path) == nil)
        try writeHook("#!/bin/sh\n", at: hook)
        let first = try #require(await workspace.riskReader().risk(path: path))
        #expect(first.findings.map(\.title) == ["Executable hook post-checkout"])
        #expect(await workspace.riskReader().read(path: path).trust == .needsApproval)
        let service = try await workspace.approvedService(for: path)
        #expect(await service.writeRefusal(path: path) == nil)
        try writeHook("#!/bin/sh\necho changed\n", at: hook)
        #expect(await workspace.riskReader().risk(path: path)?.fingerprint != first.fingerprint)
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

    @Test func approvalIsRefusedWhenTheSettingsChangedSinceTheyWereShown() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["config", "core.sshCommand", "ssh"], in: path)
        let suiteName = "beth-approvals-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let approvals = UserDefaultsRepositoryApprovals(suiteName: suiteName)
        let shown = try #require(await workspace.riskReader(approvals).risk(path: path))
        try await workspace.git(["config", "core.sshCommand", "other"], in: path)
        #expect(await workspace.riskReader(approvals).approve(path: path, fingerprint: shown.fingerprint) == false)
        #expect(await workspace.riskReader(approvals).read(path: path).trust == .needsApproval)
        let current = try #require(await workspace.riskReader(approvals).risk(path: path))
        #expect(await workspace.riskReader(approvals).approve(path: path, fingerprint: current.fingerprint))
        #expect(await workspace.riskReader(approvals).read(path: path).trust == .approved)
    }

    @Test func anUnreadableHooksFolderFailsClosed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        let hooks = path + "/.git/hooks"
        try writeHook("#!/bin/sh\n", at: hooks + "/post-checkout")
        try FileManager.default.setAttributes([.posixPermissions: 0o311], ofItemAtPath: hooks)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hooks) }
        let read = await workspace.riskReader().read(path: path)
        #expect(read.errorMessage?.contains("hooks folder") == true)
        #expect(await workspace.service.writeRefusal(path: path) != nil)
    }

    @Test func aMissingHooksFolderStaysTrusted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try FileManager.default.removeItem(atPath: path + "/.git/hooks")
        let read = await workspace.riskReader().read(path: path)
        #expect(read.trust == .trusted)
        #expect(read.errorMessage == nil)
    }

    @Test func switchAndStashRunQuietly() throws {
        let actions: [GitAction] = [.stashApply(index: 0), .stashPop(index: 0), .switchToNewBranch(branch: "n", defaultBranch: "main")]
        for action in actions {
            #expect(try action.arguments().contains("--quiet"))
        }
    }

    @Test func maskedFindingsKeepDistinctIdentifiers() {
        let entry = GitConfigEntry(scope: "local", key: "http.extraheader", value: "X-Test: 1")
        let risk = RepositoryRisk(fingerprint: "f", findings: [.config(entry, location: ""), .config(entry, location: "")])
        #expect(Set(risk.findings.map(\.id)).count == 2)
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
