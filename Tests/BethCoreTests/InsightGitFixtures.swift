import Foundation

@testable import BethCore

struct InsightGitFixtureCommit {
    var hoursAgo: Double
    var subject: String
    var files: [String] = []
}

struct InsightGitFixtureRoot {
    let path: String

    init() {
        path = NSTemporaryDirectory() + "beth-insight-git-\(UUID().uuidString)"
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: path)
    }

    @discardableResult
    func addRepository(_ relative: String) throws -> String {
        let repository = path + "/" + relative
        try FileManager.default.createDirectory(atPath: repository + "/.git/hooks", withIntermediateDirectories: true)
        try "secret".write(toFile: repository + "/.git/config", atomically: true, encoding: .utf8)
        return repository
    }

    func request(git: Bool = true, apps: Bool = false, tracked: Set<String> = []) -> InsightScanRequest {
        InsightScanRequest(
            roots: [path], sources: InsightSourceSelection(skills: false, sessions: false, git: git, apps: apps), trackedSignalKeys: tracked)
    }
}

enum InsightGitLogText {
    static func output(_ commits: [InsightGitFixtureCommit], now: Date) -> String {
        commits.map { commit in
            let seconds = Int(now.timeIntervalSince1970 - commit.hoursAgo * 3600)
            return "\u{1e}\(seconds)\u{1f}\(commit.subject)\n\n" + commit.files.joined(separator: "\n") + "\n"
        }.joined()
    }

    static func repeated(_ subject: String, times: Int, hoursAgo: Double = 5, files: [String] = []) -> [InsightGitFixtureCommit] {
        (0..<times).map { InsightGitFixtureCommit(hoursAgo: hoursAgo + Double($0), subject: subject, files: files) }
    }
}

struct InsightGitRunnerFactory {
    let now: Date
    let commits: [InsightGitFixtureCommit]
    var needsApproval = false
    var log = RequestLog()

    func runner() -> FakeCommandRunner {
        let log = log
        let output = InsightGitLogText.output(commits, now: now)
        let needsApproval = needsApproval
        return FakeCommandRunner { request in
            log.record(request)
            switch GitInvocation.subcommand(of: request) {
            case "config":
                return needsApproval
                    ? CommandResult(standardOutput: "local\tcore.fsmonitor\t/bin/example\n") : CommandResult(standardOutput: "", exitCode: 1)
            default:
                return CommandResult(standardOutput: output)
            }
        }
    }
}

struct AllowAllApprovals: RepositoryApprovals {
    func isApproved(path: String, fingerprint: String) -> Bool { true }
    func approve(path: String, fingerprint: String) {}
    func revoke(path: String) {}
}

func makeGitScanner(
    runner: any CommandRunner, now: Date, fileSystem: any InsightFileSystem = RealInsightFileSystem(),
    approvals: any RepositoryApprovals = NoRepositoryApprovals()
) -> InsightScanner {
    InsightScanner(fileSystem: fileSystem, sources: [InsightGitSource(runner: runner, approvals: approvals)], clock: { now })
}
