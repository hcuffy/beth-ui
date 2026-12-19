import Foundation
import Testing

@testable import BethCore

struct InsightMultiToolIngestionTests {
    private func collect(_ home: InsightFixtureHome, fileSystem: any InsightFileSystem = RealInsightFileSystem()) async -> [InsightParsedSession] {
        let source = InsightSessionsSource(
            locations: InsightSessionLocations(claudeFolders: { [home.path + "/.claude"] }, homeDirectory: home.path))
        let context = InsightScanContext(
            request: makeInsightRequest(), fileSystem: InsightGuardedFileSystem(base: fileSystem), now: home.now)
        return await source.collect(context: context).sessions ?? []
    }

    private func addAllTools(_ home: InsightFixtureHome) throws {
        try home.addSession(id: "claude-one", lines: [InsightLine.prompt("Please summarize the open pull requests", at: home.hoursAgo(5))])
        try home.addCursorSession(CursorSessionFixture(id: "cursor-one", prompts: ["Refactor the parser module please"], modified: home.hoursAgo(4)))
        try home.addCodexSession(lines: [CodexLine.prompt("Update the changelog entry for release", at: home.hoursAgo(3))])
        try home.addT3Messages([("thread-1", "Draft the weekly status update now", home.hoursAgo(2), "user")])
    }

    @Test func readsAllSupportedToolsAndTagsThem() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addAllTools(home)
        let sessions = await collect(home)
        #expect(Set(sessions.map(\.tool)) == Set(InsightSessionTool.allCases))
        for tool in InsightSessionTool.allCases {
            let prompts = sessions.filter { $0.tool == tool }.flatMap(\.events).compactMap { event -> String? in
                if case .prompt(let text) = event.kind { return text }
                return nil
            }
            #expect(prompts.count == 1)
        }
    }

    @Test func cursorPromptLosesItsQueryWrapper() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCursorSession(CursorSessionFixture(prompts: ["Refactor the parser module please"], modified: home.hoursAgo(1)))
        let session = try #require(await collect(home).first)
        #expect(session.events.map(\.kind) == [.prompt("Refactor the parser module please")])
    }

    @Test func codexFailingCommandBecomesFailureEvent() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCodexSession(lines: [
            CodexLine.prompt("Run the build and fix problems", at: home.hoursAgo(3)),
            CodexLine.call("make lint", id: "call-1", at: home.hoursAgo(3)),
            CodexLine.output(CodexResult(id: "call-1", exitCode: 2, text: "make: *** [lint] Error 2"), at: home.hoursAgo(3)),
            CodexLine.call("make build", id: "call-2", at: home.hoursAgo(2)),
            CodexLine.output(CodexResult(id: "call-2", exitCode: 0, text: "ok"), at: home.hoursAgo(2)),
        ])
        let session = try #require(await collect(home).first)
        let failures = session.events.compactMap { event -> InsightCommandFailure? in
            if case .commandFailure(let failure) = event.kind { return failure }
            return nil
        }
        #expect(failures.count == 1)
        #expect(failures.first?.words == ["make", "lint"])
    }

    @Test func missingToolFoldersAreSkippedQuietly() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        #expect(await collect(home).isEmpty)
        try home.addCursorSession(CursorSessionFixture(prompts: ["Only Cursor exists on this Mac"], modified: home.hoursAgo(1)))
        let sessions = await collect(home)
        #expect(sessions.map(\.tool) == [.cursor])
    }

    @Test func filesOlderThanThirtyDaysAreIgnored() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCursorSession(CursorSessionFixture(prompts: ["An old prompt from long ago"], modified: home.hoursAgo(31 * 24)))
        try home.addT3Messages([("thread-old", "An old T3 prompt from long ago", home.hoursAgo(31 * 24), "user")])
        #expect(await collect(home).isEmpty)
    }

    @Test func t3AgentAndEchoedMessagesAreLeftOut() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let echoed = "Please summarize the open pull requests"
        try home.addSession(id: "claude-echo", lines: [InsightLine.prompt(echoed, at: home.hoursAgo(5))])
        try home.addT3Messages([
            ("thread-1", echoed, home.hoursAgo(5), "user"),
            ("thread-1", "A message written by an agent", home.hoursAgo(4), "agent"),
            ("thread-1", "A different human question here", home.hoursAgo(3), "user"),
        ])
        let sessions = await collect(home)
        let t3Prompts = sessions.filter { $0.tool == .t3Code }.flatMap(\.events).compactMap { event -> String? in
            if case .prompt(let text) = event.kind { return text }
            return nil
        }
        #expect(t3Prompts == ["A different human question here"])
    }

    @Test func scannerKeepsToolOnEvidence() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        for index in 0..<3 {
            try home.addSession(
                id: "claude-\(index)",
                lines: [
                    InsightLine.prompt("Please pull the latest changes", at: home.hoursAgo(Double(index) * 30 + 2)),
                    InsightLine.prompt("Then rebase my feature branch", at: home.hoursAgo(Double(index) * 30 + 1)),
                ])
        }
        try home.addCursorSession(
            CursorSessionFixture(
                id: "cursor-a", prompts: ["Please pull the latest changes", "Then rebase my feature branch"], modified: home.hoursAgo(100)))
        let result = await InsightScanner(homeDirectory: home.path).scan(request: makeInsightRequest())
        let workflow = try #require(result.insights.first { $0.kind == .repeatedWorkflow })
        #expect(workflow.evidence.tools == [.claudeCode, .cursor])
        #expect(workflow.evidence.count == 4)
    }
}
