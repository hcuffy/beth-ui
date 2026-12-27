import BethCore
import Foundation
import Testing

struct IsolatedGitRunner: CommandRunner {
    static let environment = [
        "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
    ]

    let timeout: TimeInterval

    func run(_ request: CommandRequest) async throws -> CommandResult {
        var isolated = request
        isolated.environmentOverrides.merge(Self.environment) { current, _ in current }
        return try await ProcessCommandRunner(timeout: timeout).run(isolated)
    }
}

struct GitTestWorkspace {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-git-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func cleanup() {
        let directory = root
        Thread.detachNewThread { try? FileManager.default.removeItem(at: directory) }
    }

    var service: GitActionService {
        GitActionService(
            runnerFactory: { IsolatedGitRunner(timeout: $0) }, inheritedEnvironment: [:], pushPolicy: { GitPushPolicy(protectedBranches: []) })
    }

    func guardedService(protectedBranches: [String] = GitPushPolicy.defaultProtectedBranches) -> GitActionService {
        GitActionService(
            runnerFactory: { IsolatedGitRunner(timeout: $0) }, inheritedEnvironment: [:],
            pushPolicy: { GitPushPolicy(protectedBranches: protectedBranches) })
    }

    func approvedService(for path: String) async throws -> GitActionService {
        let request = GitInvocation.request(GitInvocation.configProbeArguments, path: path)
        let probe = try GitInvocation.configProbe(from: await IsolatedGitRunner(timeout: 30).run(request))
        var approved = service
        approved.approvals = FixedApprovals(fingerprint: probe?.fingerprint ?? "")
        return approved
    }

    var backups: ConflictBackupStore {
        ConflictBackupStore(rootDirectory: root.appendingPathComponent("backups", isDirectory: true))
    }

    var queries: GitRepositoryQueries {
        GitRepositoryQueries(runner: IsolatedGitRunner(timeout: 30), limiter: AsyncSemaphore(limit: 2))
    }

    func directory(_ name: String) -> String {
        root.appendingPathComponent(name).path
    }

    @discardableResult
    func git(_ arguments: [String], in directory: String, allowFailure: Bool = false) async throws -> String {
        let configuration = ["-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false"]
        let request = CommandRequest(executable: "/usr/bin/git", arguments: configuration + arguments, workingDirectory: directory)
        let result = try await IsolatedGitRunner(timeout: 30).run(request)
        let output = result.standardOutput + result.standardError
        guard result.exitCode == 0 || allowFailure else {
            throw GitTestError(message: "git \(arguments.joined(separator: " ")) failed: \(output)")
        }
        return output
    }

    func makeRepository(_ name: String) async throws -> String {
        let path = directory(name)
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        try await git(["init", "-b", "main"], in: path)
        return path
    }

    func makeBareOrigin(_ name: String = "origin.git") async throws -> String {
        let path = directory(name)
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        try await git(["init", "--bare", "-b", "main"], in: path)
        return path
    }

    func write(_ text: String, to file: String, in repository: String) throws {
        let url = URL(fileURLWithPath: repository).appendingPathComponent(file)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func read(_ file: String, in repository: String) throws -> String {
        try String(contentsOfFile: repository + "/" + file, encoding: .utf8)
    }

    func commit(_ message: String, file: String, text: String, in repository: String) async throws {
        try write(text, to: file, in: repository)
        try await git(["add", "--", file], in: repository)
        try await git(["commit", "-m", message], in: repository)
    }

    func conflict(_ file: String, in repository: String) async throws -> UnmergedFile {
        try #require(await queries.unmergedFiles(path: repository).first { $0.path == file })
    }

    func makeConflict(_ file: String, in repository: String) async throws {
        try await commit("Base", file: file, text: "a\n", in: repository)
        try await git(["checkout", "-b", "topic"], in: repository)
        try await commit("Topic", file: file, text: "topic\n", in: repository)
        try await git(["checkout", "main"], in: repository)
        try await commit("Main", file: file, text: "main\n", in: repository)
        try await git(["merge", "topic"], in: repository, allowFailure: true)
    }

    func repositoryModel(at path: String) async -> GitRepository {
        await GitRepositoryReader(runner: IsolatedGitRunner(timeout: 30), limiter: AsyncSemaphore(limit: 2)).read(path: path)
    }
}

struct GitTestError: Error, CustomStringConvertible {
    let message: String

    var description: String { message }
}

struct FixedApprovals: RepositoryApprovals {
    let fingerprint: String

    func isApproved(path: String, fingerprint: String) -> Bool { fingerprint == self.fingerprint }

    func approve(path: String, fingerprint: String) {}

    func revoke(path: String) {}
}
