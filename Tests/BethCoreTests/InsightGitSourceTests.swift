import Foundation
import Testing

@testable import BethCore

struct InsightGitSourceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func scan(
        _ factory: InsightGitRunnerFactory, root: InsightGitFixtureRoot, approvals: any RepositoryApprovals = NoRepositoryApprovals(),
        tracked: Set<String> = []
    ) async -> InsightScanResult {
        await makeGitScanner(runner: factory.runner(), now: now, approvals: approvals).scan(request: root.request(tracked: tracked))
    }

    @Test func threeFormatFixupsInSevenDaysSuggestAutomation() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let commits = InsightGitLogText.repeated("Fix formatting", times: 3)
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root)
        let insight = try #require(result.insights.first { $0.kind == .automateStep })
        #expect(insight.title == "Run `make format` before committing")
        #expect(insight.evidence.count == 3)
        #expect(insight.evidence.examples == ["Fix formatting"])
        #expect(insight.estimatedMinutesPerWeek == 9)
        #expect(result.occurrences[insight.signalKey]?.count == 3)
    }

    @Test func twoFixupsOrOldOnesAreBelowTheThreshold() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let commits = InsightGitLogText.repeated("Fix lint", times: 2) + InsightGitLogText.repeated("Fix lint", times: 5, hoursAgo: 24 * 10)
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root)
        #expect(result.insights.isEmpty)
        #expect(result.occurrences[InsightKeys.make("git-fixup", "lint")]?.count == 7)
    }

    @Test func revertsInThirtyDaysSuggestFixingTheCause() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let commits = [
            InsightGitFixtureCommit(hoursAgo: 24 * 20, subject: "Revert \"Add cache\""),
            InsightGitFixtureCommit(hoursAgo: 24 * 3, subject: "Revert \"Add sync\""),
        ]
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root)
        let insight = try #require(result.insights.first)
        #expect(insight.kind == .fixRecurringFailure)
        #expect(insight.evidence.count == 2)
        #expect(insight.evidence.window.duration == 30 * 24 * 3600)
    }

    @Test func fileInThreeFixCommitsIsReportedWithItsPath() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let commits = (0..<3).map {
            InsightGitFixtureCommit(hoursAgo: 24 * Double($0 + 1), subject: "Fix crash \($0)", files: ["Sources/My View.swift", "Other\($0).swift"])
        }
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root)
        let insight = try #require(result.insights.first)
        #expect(insight.kind == .fixRecurringFailure)
        #expect(insight.title.contains("Sources/My View.swift"))
        #expect(insight.signalKey.hasPrefix("fix-file: app/"))
        #expect(insight.evidence.count == 3)
    }

    @Test func protectedFileNamesInHistoryAreRedacted() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let commits = (0..<3).map { InsightGitFixtureCommit(hoursAgo: Double($0 + 1), subject: "Fix env", files: ["config/.env.local"]) }
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root)
        let insight = try #require(result.insights.first { $0.signalKey.hasPrefix("fix-file") })
        #expect(insight.signalKey.contains("[hidden]"))
        #expect(!insight.signalKey.contains(".env"))
    }

    @Test func trackedFileKeyGetsOccurrencesBelowThreshold() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let key = InsightKeys.make("fix-file", "app/a.swift")
        let commits = [InsightGitFixtureCommit(hoursAgo: 5, subject: "Fix a", files: ["a.swift"])]
        let result = await scan(InsightGitRunnerFactory(now: now, commits: commits), root: root, tracked: [key])
        #expect(result.insights.isEmpty)
        #expect(result.occurrences[key]?.count == 1)
    }

    @Test func untrustedRepositoryIsSkippedCountedAndNeverLogged() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let factory = InsightGitRunnerFactory(now: now, commits: InsightGitLogText.repeated("Fix lint", times: 4), needsApproval: true)
        let result = await scan(factory, root: root)
        #expect(result.skippedRepositoryCount == 1)
        #expect(result.insights.isEmpty)
        #expect(!factory.log.subcommands.contains("log"))
    }

    @Test func approvedRepositoryIsRead() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let factory = InsightGitRunnerFactory(now: now, commits: InsightGitLogText.repeated("Fix lint", times: 4), needsApproval: true)
        let result = await scan(factory, root: root, approvals: AllowAllApprovals())
        #expect(result.skippedRepositoryCount == 0)
        #expect(result.insights.count == 1)
        #expect(factory.log.subcommands.first == "config")
        #expect(factory.log.subcommands.last == "log")
    }

    @Test func logRunsOnlyThroughGitInvocationWithSafetyArguments() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        let repository = try root.addRepository("app")
        let factory = InsightGitRunnerFactory(now: now, commits: [])
        _ = await scan(factory, root: root)
        let log = try #require(factory.log.requests.last)
        #expect(log.executable == GitInvocation.executable)
        #expect(Array(log.arguments.prefix(GitInvocation.safetyArguments.count)) == GitInvocation.safetyArguments)
        #expect(log.arguments.contains("--no-merges"))
        #expect(log.arguments.contains("--name-only"))
        #expect(log.workingDirectory == repository)
    }

    @Test func nothingInsideDotGitIsEverTouched() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        try root.addRepository("deep/one/two/repo")
        let spy = RecordingInsightFileSystem()
        let factory = InsightGitRunnerFactory(now: now, commits: [])
        let result = await makeGitScanner(runner: factory.runner(), now: now, fileSystem: spy).scan(request: root.request())
        #expect(!spy.calls.isEmpty)
        #expect(spy.calls.allSatisfy { !$0.contains("/.git") })
        #expect(result.skippedProtectedCount == 0)
        #expect(factory.log.subcommands.filter { $0 == "log" }.count == 2)
    }

    @Test func repositoriesBeyondDepthFourAreNotFound() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("a/b/c/d/e/repo")
        try root.addRepository("node_modules/pkg")
        let factory = InsightGitRunnerFactory(now: now, commits: [])
        _ = await scan(factory, root: root)
        #expect(factory.log.requests.isEmpty)
    }

    @Test func gitOffRunsNoProcessAndWalksNothing() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let spy = RecordingInsightFileSystem()
        let factory = InsightGitRunnerFactory(now: now, commits: [])
        let scanner = makeGitScanner(runner: factory.runner(), now: now, fileSystem: spy)
        _ = await scanner.scan(request: root.request(git: false))
        #expect(factory.log.requests.isEmpty)
        #expect(spy.calls.isEmpty)
    }

    @Test func failingGitLogIsIgnored() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let runner = FakeCommandRunner { _ in CommandResult(standardOutput: "", standardError: "fatal", exitCode: 128) }
        let result = await makeGitScanner(runner: runner, now: now).scan(request: root.request())
        #expect(result.insights.isEmpty)
        #expect(result.skippedRepositoryCount == 0)
    }
}
