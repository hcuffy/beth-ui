import BethCore
import Foundation
import Testing

struct ProjectScannerTests {
    private func makeFolder(_ names: [String], gitNames: Set<String>) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-scan-\(UUID().uuidString)")
        for name in names {
            let folder = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if gitNames.contains(name) {
                try FileManager.default.createDirectory(at: folder.appendingPathComponent(".git"), withIntermediateDirectories: true)
            }
        }
        return root
    }

    @Test func findsRepositoriesSkipsHiddenAndNonGit() async throws {
        let root = try makeFolder(["zeta", "alpha-service", ".hidden-repo", "plain-folder"], gitNames: ["zeta", "alpha-service", ".hidden-repo"])
        defer { try? FileManager.default.removeItem(at: root) }
        let repositories = await ProjectScanner(runner: GitFixtures.healthyRunner()).scan(folderPath: root.path).repositories
        #expect(repositories.map(\.name) == ["alpha-service", "zeta"])
        #expect(repositories[0].currentBranch == "main")
        #expect(repositories[0].branches.first?.isCurrent == true)
        #expect(repositories[0].worktrees.count == 3)
    }

    @Test func gitFileCountsAsRepository() async throws {
        let root = try makeFolder(["linked"], gitNames: [])
        defer { try? FileManager.default.removeItem(at: root) }
        try "gitdir: /elsewhere".write(to: root.appendingPathComponent("linked/.git"), atomically: true, encoding: .utf8)
        let paths = ProjectScanner(runner: GitFixtures.healthyRunner()).repositoryPaths(in: root.path)
        #expect(paths.count == 1)
    }

    @Test func oneFailingRepositoryDoesNotBreakOthers() async throws {
        let root = try makeFolder(["good-one", "broken-one", "good-two"], gitNames: ["good-one", "broken-one", "good-two"])
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = FakeCommandRunner { request in
            if request.workingDirectory?.hasSuffix("broken-one") == true {
                return CommandResult(standardOutput: "", standardError: "fatal: not a git repository", exitCode: 128)
            }
            if GitInvocation.subcommand(of: request) == "config" {
                return CommandResult(standardOutput: "", exitCode: 1)
            }
            return CommandResult(standardOutput: GitFixtures.cleanStatus)
        }
        let repositories = await ProjectScanner(runner: runner, concurrencyLimit: 2).scan(folderPath: root.path).repositories
        #expect(repositories.map(\.name) == ["broken-one", "good-one", "good-two"])
        #expect(repositories[0].errorMessage == "fatal: not a git repository")
        #expect(repositories[1].errorMessage == nil)
        #expect(repositories[2].currentBranch == "main")
    }

    @Test func runnerThrowingBecomesErrorEntry() async throws {
        let root = try makeFolder(["slow-one"], gitNames: ["slow-one"])
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = FakeCommandRunner { _ in throw CommandRunnerError.timedOut }
        let repositories = await ProjectScanner(runner: runner).scan(folderPath: root.path).repositories
        #expect(repositories.count == 1)
        #expect(repositories[0].errorMessage != nil)
    }

    @Test func missingFolderGivesEmptyResult() async {
        let repositories = await ProjectScanner(runner: GitFixtures.healthyRunner()).scan(folderPath: "/nonexistent-beth-folder").repositories
        #expect(repositories.isEmpty)
    }
}
