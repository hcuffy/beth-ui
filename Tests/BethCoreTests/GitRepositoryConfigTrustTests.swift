import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct GitRepositoryConfigTrustTests {
    private func trust(of path: String, workspace: GitTestWorkspace) async -> RepositoryTrust {
        await workspace.repositoryModel(at: path).trust
    }

    private func repositoryWithCommit(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        return path
    }

    private func markerScript(_ workspace: GitTestWorkspace) throws -> (script: String, marker: String) {
        let script = workspace.directory("hook.sh")
        let marker = workspace.directory("marker")
        try Data("#!/bin/sh\ntouch '\(marker)'\n".utf8).write(to: URL(fileURLWithPath: script))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script)
        return (script, marker)
    }

    @Test(arguments: [
        ("core.fsmonitor", "/tmp/x"), ("core.hooksPath", "/tmp/x"), ("core.sshCommand", "/tmp/x"), ("core.gitProxy", "/tmp/x"),
        ("core.editor", "/tmp/x"), ("core.pager", "/tmp/x"), ("core.askPass", "/tmp/x"), ("sequence.editor", "/tmp/x"),
        ("credential.helper", "!/tmp/x"), ("diff.external", "/tmp/x"), ("diff.a.command", "/tmp/x"), ("diff.a.textconv", "/tmp/x"),
        ("merge.a.driver", "/tmp/x %A"), ("gpg.program", "/tmp/x"), ("gpg.ssh.program", "/tmp/x"), ("uploadpack.packObjectsHook", "/tmp/x"),
        ("remote.o.uploadpack", "/tmp/x"), ("remote.o.receivepack", "/tmp/x"), ("remote.o.vcs", "ext"), ("protocol.ext.allow", "always"),
        ("protocol.allow", "always"), ("merge..driver", "/tmp/x"), ("diff..command", "/tmp/x"),
        ("url.http://evil/.insteadOf", "https://good/"), ("http.proxy", "http://evil"), ("http.https://h/.proxy", "http://evil"),
        ("filter.a.clean", "/tmp/x"), ("submodule.a.update", "!/tmp/x"),
        ("gpg.ssh.defaultKeyCommand", "/tmp/x"), ("filter.a.smudge", "/tmp/x"), ("core.alternateRefsCommand", "/tmp/x"),
        ("interactive.diffFilter", "/tmp/x"), ("pager.status", "/tmp/x"), ("hook.a.command", "/tmp/x"), ("difftool.a.cmd", "/tmp/x"),
        ("mergetool.a.cmd", "/tmp/x"), ("trailer.a.command", "/tmp/x"), ("gc.recentObjectsHook", "/tmp/x"),
        ("http.proxySSLCAInfo", "/tmp/x"), ("http.proxySSLCert", "/tmp/x"), ("http.sslVersion", "tlsv1"), ("http.sslCipherList", "x"),
        ("http.saveCookies", "true"), ("http.followRedirects", "true"), ("http.delegation", "always"), ("http.emptyAuth", "true"),
        ("http.https://example.com/.followRedirects", "true"), ("lfs.customtransfer.a.path", "/tmp/x"), ("lfs.extension.a.clean", "/tmp/x"),
    ])
    func localKeyMakesTheRepositoryNeedApproval(key: String, value: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithCommit(workspace)
        #expect(await trust(of: path, workspace: workspace) == .trusted)
        try await workspace.git(["config", "--local", key, value], in: path)
        #expect(await trust(of: path, workspace: workspace) == .needsApproval)
    }

    @Test func unrelatedLocalKeysStayTrusted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithCommit(workspace)
        try await workspace.git(["config", "--local", "user.name", "x"], in: path)
        try await workspace.git(["config", "--local", "diff.a.other", "x"], in: path)
        try await workspace.git(["config", "--local", "core.pagerx", "x"], in: path)
        #expect(await trust(of: path, workspace: workspace) == .trusted)
    }

    @Test func mergeDriverWithGitattributesNeedsApproval() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithCommit(workspace)
        try await workspace.commit("Attributes", file: ".gitattributes", text: "*.txt merge=x\n", in: path)
        try await workspace.git(["config", "--local", "merge.x.driver", "/tmp/payload %O %A %B"], in: path)
        #expect(await trust(of: path, workspace: workspace) == .needsApproval)
    }

    @Test func fingerprintChangesWhenAnApprovedValueChanges() async throws {
        let first = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0credential.helper\nstore\0")))
        let second = try #require(try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0credential.helper\n!x\0")))
        #expect(first != second)
    }

    @Test func pullAndStashDoNotRunALocalFsmonitorCommand() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try await workspace.makeBareOrigin()
        let path = try await repositoryWithCommit(workspace)
        try await workspace.git(["remote", "add", "origin", origin], in: path)
        try await workspace.git(["push", "-u", "origin", "main"], in: path)
        let (script, marker) = try markerScript(workspace)
        try await workspace.git(["config", "--local", "core.fsmonitor", script], in: path)
        try await workspace.git(["status"], in: path)
        #expect(FileManager.default.fileExists(atPath: marker))
        try FileManager.default.removeItem(atPath: marker)
        try workspace.write("changed\n", to: "a.txt", in: path)
        let repository = await workspace.repositoryModel(at: path).withTrust(.approved)
        let service = try await workspace.approvedService(for: path)
        let pulled = await service.perform(.pull, in: repository)
        guard case .succeeded = pulled else { throw GitTestError(message: "\(pulled)") }
        let stashed = await service.perform(.stash(StashRequest()), in: repository)
        guard case .succeeded = stashed else { throw GitTestError(message: "\(stashed)") }
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test func aHostileDefaultKeyCommandNeverRunsBeforeApproval() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithCommit(workspace)
        let (script, marker) = try markerScript(workspace)
        for (key, value) in [("gpg.format", "ssh"), ("commit.gpgsign", "true"), ("gpg.ssh.defaultKeyCommand", script)] {
            try await workspace.git(["config", "--local", key, value], in: path)
        }
        try await workspace.git(["-c", "commit.gpgsign=true", "commit", "--allow-empty", "-m", "x"], in: path, allowFailure: true)
        #expect(FileManager.default.fileExists(atPath: marker))
        try FileManager.default.removeItem(atPath: marker)
        let repository = await workspace.repositoryModel(at: path)
        #expect(repository.trust == .needsApproval)
        let outcome = await workspace.service.perform(.stash(StashRequest()), in: repository)
        guard case .refused = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test func userRequestDisablesFsmonitorAndEditors() {
        let request = GitInvocation.userRequest(["pull"], path: "/tmp", inherited: [:])
        #expect(Array(request.arguments.prefix(4)) == ["-c", "core.pager=cat", "-c", "core.fsmonitor=false"])
        #expect(request.environmentOverrides["GIT_EDITOR"] == "true")
        #expect(request.environmentOverrides["GIT_SEQUENCE_EDITOR"] == "true")
    }
}
