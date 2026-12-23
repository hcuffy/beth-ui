import Foundation
import Testing

@testable import BethCore

private struct StubT3Reader: InsightT3Reading {
    var result: InsightT3ReadResult
    var delay: Duration?

    func read(_ request: InsightT3ReadRequest) async -> InsightT3ReadResult {
        if let delay { try? await Task.sleep(for: delay) }
        return result
    }
}

struct InsightT3SourceOutcomeTests {
    private func collect(_ home: InsightFixtureHome, reader: any InsightT3Reading) async -> InsightSourceOutput {
        let source = InsightSessionsSource(
            locations: InsightSessionLocations(claudeFolders: { [home.path + "/.claude"] }, homeDirectory: home.path), t3Reader: reader)
        let context = InsightScanContext(
            request: makeInsightRequest(), fileSystem: InsightGuardedFileSystem(base: RealInsightFileSystem()), now: home.now)
        return await source.collect(context: context)
    }

    private func homeWithT3() throws -> InsightFixtureHome {
        let home = InsightFixtureHome()
        try home.addT3Messages([("thread", "A real question about the build", home.hoursAgo(1), "user")])
        return home
    }

    @Test(arguments: [
        (InsightT3ReadOutcome.busy, "T3 Code (database busy)"),
        (.unreadable, "T3 Code (database not readable)"),
        (.timedOut, "T3 Code (reader took too long)"),
        (.failed, "T3 Code (reader failed)"),
    ])
    func everyFailureIsShownAsAnUnreadableSource(_ outcome: InsightT3ReadOutcome, _ note: String) async throws {
        let home = try homeWithT3()
        defer { home.remove() }
        let output = await collect(home, reader: StubT3Reader(result: InsightT3ReadResult(outcome: outcome)))
        #expect(output.unreadableSources == [note])
        #expect(output.sessions?.isEmpty ?? true)
    }

    @Test func aCancelledReadAddsNoNote() async throws {
        let home = try homeWithT3()
        defer { home.remove() }
        let output = await collect(home, reader: StubT3Reader(result: InsightT3ReadResult(outcome: .cancelled)))
        #expect(output.unreadableSources.isEmpty)
    }

    @Test func sessionsFromTheReaderAreKept() async throws {
        let home = try homeWithT3()
        defer { home.remove() }
        let session = InsightParsedSession(
            id: "t3-x", events: [InsightSessionEvent(date: home.hoursAgo(1), kind: .prompt("Check the build output again"))], tool: .t3Code)
        let output = await collect(home, reader: StubT3Reader(result: InsightT3ReadResult(sessions: [session], bytesRead: 5)))
        #expect(output.sessions?.map(\.id) == ["t3-x"])
        #expect(output.unreadableSources.isEmpty)
    }

    @Test func aMissingDatabaseNeverCallsTheReader() async {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let output = await collect(home, reader: StubT3Reader(result: InsightT3ReadResult(outcome: .failed)))
        #expect(output.unreadableSources.isEmpty)
    }
}

struct InsightT3HelperLocatorTests {
    private func makeExecutable(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try "#!/bin/sh\n".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    @Test func prefersTheHelperInsideTheAppBundle() throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let bundle = fixture.directory + "/Beth.app"
        try makeExecutable(bundle + "/Contents/Helpers/beth")
        try makeExecutable(fixture.directory + "/BethCLI")
        let located = InsightT3HelperLocator.locate(bundlePath: bundle, executablePath: fixture.directory + "/Beth")
        #expect(located == bundle + "/Contents/Helpers/beth")
    }

    @Test func fallsBackToTheCommandLineBuildNextToTheExecutable() throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        try makeExecutable(fixture.directory + "/BethCLI")
        let located = InsightT3HelperLocator.locate(bundlePath: fixture.directory + "/none.app", executablePath: fixture.directory + "/Beth")
        #expect(located == fixture.directory + "/BethCLI")
    }

    @Test func findsNothingWhenNeitherExists() throws {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        #expect(InsightT3HelperLocator.locate(bundlePath: fixture.directory + "/none.app", executablePath: fixture.directory + "/Beth") == nil)
        #expect(InsightT3HelperLocator.locate(bundlePath: fixture.directory + "/none.app", executablePath: nil) == nil)
    }
}
