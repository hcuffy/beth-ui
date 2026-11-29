import BethCore
import Foundation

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
        try? FileManager.default.removeItem(at: root)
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
    func git(_ arguments: [String], in directory: String, allowFailure: Bool = false) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        process.environment = ProcessInfo.processInfo.environment.merging(IsolatedGitRunner.environment) { _, new in new }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 || allowFailure else {
            throw GitTestError(message: "git \(arguments.joined(separator: " ")) failed: \(output)")
        }
        return output
    }

    func makeRepository(_ name: String) throws -> String {
        let path = directory(name)
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        try git(["init", "-b", "main"], in: path)
        return path
    }

    func makeBareOrigin(_ name: String = "origin.git") throws -> String {
        let path = directory(name)
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        try git(["init", "--bare", "-b", "main"], in: path)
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

    func commit(_ message: String, file: String, text: String, in repository: String) throws {
        try write(text, to: file, in: repository)
        try git(["add", "--", file], in: repository)
        try git(["commit", "-m", message], in: repository)
    }

    func repositoryModel(at path: String) async -> GitRepository {
        await GitRepositoryReader(runner: IsolatedGitRunner(timeout: 30), limiter: AsyncSemaphore(limit: 2)).read(path: path)
    }
}

struct GitTestError: Error, CustomStringConvertible {
    let message: String

    var description: String { message }
}
