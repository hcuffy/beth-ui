import Foundation
import Testing

@testable import BethCore

struct InsightAppsSourceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeFolder(apps: [String]) throws -> InsightGitFixtureRoot {
        let root = InsightGitFixtureRoot()
        for name in apps { try FileManager.default.createDirectory(atPath: root.path + "/" + name, withIntermediateDirectories: true) }
        return root
    }

    private func source(folders: [String], runner: any CommandRunner, brew: String? = "/opt/homebrew/bin/brew") -> InsightAppsSource {
        InsightAppsSource(folders: folders, runner: runner, locateBrew: { brew })
    }

    private func collect(_ source: InsightAppsSource, fileSystem: InsightFileSystem = RealInsightFileSystem()) async -> InsightSourceOutput {
        let context = InsightScanContext(
            request: InsightScanRequest(roots: [], sources: InsightSourceSelection(skills: false, sessions: false, git: false, apps: true)),
            fileSystem: InsightGuardedFileSystem(base: fileSystem), now: now)
        return await source.collect(context: context)
    }

    @Test func listsAppNamesAndBrewPackages() async throws {
        let folder = try makeFolder(apps: ["Xcode.app", "Notes.txt", "Fork.app"])
        defer { folder.remove() }
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: request.arguments.contains("--cask") ? "iterm2\n" : "SwiftLint\njq\n")
        }
        let output = await collect(source(folders: [folder.path], runner: runner))
        let installed = try #require(output.installedTools)
        #expect(installed.appNames == ["xcode", "fork"])
        #expect(installed.formulae == ["swiftlint", "jq"])
        #expect(installed.casks == ["iterm2"])
        #expect(log.requests.map(\.arguments) == [["list", "--formula", "-1"], ["list", "--cask", "-1"]])
        #expect(log.requests.allSatisfy { $0.executable == "/opt/homebrew/bin/brew" })
    }

    @Test func missingBrewMeansNoPackagesAndNoProcess() async throws {
        let folder = try makeFolder(apps: ["Fork.app"])
        defer { folder.remove() }
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: "x")
        }
        let output = await collect(source(folders: [folder.path], runner: runner, brew: nil))
        #expect(output.installedTools?.formulae == [])
        #expect(output.installedTools?.appNames == ["fork"])
        #expect(log.requests.isEmpty)
    }

    @Test func brewFailureIsNotAnError() async {
        let runner = FakeCommandRunner { _ in throw CommandRunnerError.timedOut }
        let output = await collect(source(folders: [], runner: runner))
        #expect(output.installedTools == InsightInstalledTools())
    }

    @Test func appsOffMeansNoListingAndNoProcess() async throws {
        let folder = try makeFolder(apps: ["Fork.app"])
        defer { folder.remove() }
        let spy = RecordingInsightFileSystem()
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: "")
        }
        let scanner = InsightScanner(
            fileSystem: spy, sources: [source(folders: [folder.path], runner: runner)], clock: { Date() })
        let result = await scanner.scan(
            request: InsightScanRequest(
                roots: [], sources: InsightSourceSelection(skills: true, sessions: true, git: true, apps: false)))
        #expect(spy.calls.isEmpty)
        #expect(log.requests.isEmpty)
        #expect(result.insights.isEmpty)
    }

    @Test func appsAreListedWithNamesOnly() async throws {
        let folder = try makeFolder(apps: ["Fork.app"])
        defer { folder.remove() }
        let spy = RecordingInsightFileSystem()
        _ = await collect(source(folders: [folder.path], runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }), fileSystem: spy)
        #expect(spy.calls == ["list:" + folder.path])
    }
}
