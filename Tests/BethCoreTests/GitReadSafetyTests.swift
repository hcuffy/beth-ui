import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct GitReadSafetyTests {
    private struct SignedFixture {
        let path: String
        let marker: String
    }

    private func signedRepository(_ workspace: GitTestWorkspace) async throws -> SignedFixture {
        let path = try await workspace.makeRepository("work")
        let marker = workspace.directory("ran")
        let script = workspace.directory("gpg.sh")
        try workspace.write(
            """
            #!/bin/sh
            case "$*" in *--verify*) echo ran > "\(marker)"; exit 1;; esac
            cat >/dev/null
            printf '\\n[GNUPG:] SIG_CREATED D\\n' >&2
            printf -- '-----BEGIN PGP SIGNATURE-----\\n\\nabc\\n-----END PGP SIGNATURE-----\\n'

            """, to: "gpg.sh", in: workspace.root.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script)
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try await workspace.git(["checkout", "-b", "side"], in: path)
        try workspace.write("side\n", to: "a.txt", in: path)
        try await workspace.git(["-c", "gpg.program=\(script)", "commit", "-a", "-S", "-m", "Signed"], in: path)
        try await workspace.git(["config", "gpg.program", script], in: path)
        try await workspace.git(["config", "log.showSignature", "true"], in: path)
        try await workspace.git(["log", "-n", "1"], in: path)
        #expect(FileManager.default.fileExists(atPath: marker))
        try FileManager.default.removeItem(atPath: marker)
        return SignedFixture(path: path, marker: marker)
    }

    private func resolver(_ workspace: GitTestWorkspace, service: GitActionService, path: String) throws -> ConflictResolverModel {
        let defaults = try #require(UserDefaults(suiteName: "beth-read-safety-\(UUID().uuidString)"))
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: service, queries: workspace.queries, backups: workspace.backups),
            settings: AppSettings(userDefaults: defaults),
            aiService: AIResolveService(executable: nil, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }),
            repositoryProvider: { nil }, onChanged: { _ in })
        return ConflictResolverModel(repositoryPath: path, environment: environment)
    }

    @Test func queriesNeverVerifySignatures() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await signedRepository(workspace)
        #expect(await workspace.queries.recentCommits(path: fixture.path).first?.subject == "Signed")
        #expect(!FileManager.default.fileExists(atPath: fixture.marker))
    }

    @Test func presentPushRefusesWithoutReadingGit() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try await workspace.makeBareOrigin()
        let fixture = try await signedRepository(workspace)
        try await workspace.git(["remote", "add", "origin", origin], in: fixture.path)
        let status = GitStatusSummary(branchName: "side", isDetached: false, changedFileCount: 0)
        let repository = GitRepository(path: fixture.path, status: status, listings: GitRepositoryListings(branches: [], worktrees: []))
        let log = RequestLog()
        let queries = GitRepositoryQueries(
            runner: FakeCommandRunner { request in
                log.record(request)
                return CommandResult(standardOutput: "")
            })
        let store = GitActionsStore(service: workspace.service, queries: queries, onChanged: { _ in })
        await store.presentPush(for: repository)
        #expect(store.sheet == nil)
        guard case .refused = store.report?.outcome else { throw GitTestError(message: "not refused") }
        #expect(log.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.marker))
    }

    @Test func theConflictResolverRefusesToLoadAnUntrustedRepository() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await signedRepository(workspace)
        try await workspace.git(["checkout", "main"], in: fixture.path)
        try workspace.write("main\n", to: "a.txt", in: fixture.path)
        try await workspace.git(["commit", "-a", "-m", "Main"], in: fixture.path)
        try await workspace.git(["cherry-pick", "side"], in: fixture.path, allowFailure: true)
        try? FileManager.default.removeItem(atPath: fixture.marker)
        let model = try resolver(workspace, service: workspace.service, path: fixture.path)
        await model.load()
        #expect(model.refusal != nil && model.entries.isEmpty && model.operation == nil && !model.isLoading)
        #expect(!FileManager.default.fileExists(atPath: fixture.marker))
        let approved = try resolver(workspace, service: try await workspace.approvedService(for: fixture.path), path: fixture.path)
        await approved.load()
        #expect(approved.refusal == nil && approved.entries.map(\.id) == ["a.txt"])
        #expect(!FileManager.default.fileExists(atPath: fixture.marker))
    }

    @Test func aChangeOnTheSecondLineOfAnApprovedValueRefuses() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.git(["config", "filter.x.clean", "cat\ntrue"], in: path)
        let service = try await workspace.approvedService(for: path)
        #expect(await service.writeRefusal(path: path) == nil)
        try await workspace.git(["config", "filter.x.clean", "cat\ntouch PWNED"], in: path)
        #expect(await service.writeRefusal(path: path) != nil)
    }

    @Test func reorderingRepeatedValuesChangesTheFingerprint() throws {
        let first = try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0filter.x.clean\na\0local\0filter.x.clean\nb\0"))
        let second = try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0filter.x.clean\nb\0local\0filter.x.clean\na\0"))
        #expect(first != second)
    }

    @Test func unreadableProbeOutputThrows() {
        #expect(throws: GitReadError.self) { try GitInvocation.configProbe(from: CommandResult(standardOutput: "local\0")) }
    }

    @Test func aFailedPushUrlLookupRefuses() async {
        let runner = FakeCommandRunner { request in
            switch GitInvocation.subcommand(of: request) {
            case "symbolic-ref": CommandResult(standardOutput: "refs/heads/topic\n")
            case "remote" where request.arguments.contains("get-url"): CommandResult(standardOutput: "", exitCode: 2)
            case "remote": CommandResult(standardOutput: "origin\n")
            default: CommandResult(standardOutput: "", exitCode: 1)
            }
        }
        let service = GitActionService(runnerFactory: { _ in runner }, inheritedEnvironment: [:])
        let repository = GitRepository(path: "/work/app", branches: [])
        await #expect(throws: GitPushTargetError.unknownPushUrl(remote: "origin")) {
            try await service.pushTarget(for: .pushToOrigin(branch: "topic"), in: repository)
        }
    }

    @Test func thePushTitleNamesTheResolvedRemote() {
        let target = GitPushTarget(remote: "upstream", source: "x", destination: "x")
        #expect(GitAction.pushToOrigin(branch: "x").title(for: target) == "Push to upstream")
        #expect(GitAction.push.title(for: target) == "Push")
    }
}
