import Foundation
import Testing

@testable import BethCore

struct TranscriptParserTests {
    @Test func titlePrefersCustomOverAiOverSummaryOverFirstPrompt() {
        let lines = [SessionFixtures.user("Please fix the login bug")]
        #expect(SessionFixtures.parse(lines).title == "Please fix the login bug")
        #expect(SessionFixtures.parse(lines + [SessionFixtures.title(kind: "summary", "Summary title")]).title == "Summary title")
        #expect(SessionFixtures.parse(lines + [SessionFixtures.title(kind: "ai", "Generated title")]).title == "Generated title")
        let custom = lines + [SessionFixtures.title(kind: "ai", "Generated title"), SessionFixtures.title(kind: "custom", "My title")]
        #expect(SessionFixtures.parse(custom).title == "My title")
        #expect(SessionFixtures.parse([]).title == "(empty conversation)")
    }

    @Test func summaryDoesNotReplaceAiTitle() {
        let summary = SessionFixtures.parse([SessionFixtures.title(kind: "ai", "Generated"), SessionFixtures.title(kind: "summary", "Other")])
        #expect(summary.title == "Generated")
    }

    @Test func firstPromptIsCutAndNoiseIsSkipped() {
        let long = String(repeating: "word ", count: 60)
        let summary = SessionFixtures.parse([
            SessionFixtures.user("<system-reminder>ignore</system-reminder>"),
            SessionFixtures.user("Caveat: generated"),
            SessionFixtures.user(long),
        ])
        #expect(summary.firstUserText.count <= TranscriptParser.maximumTitleLength)
        #expect(summary.firstUserText.hasPrefix("word word"))
    }

    @Test func slashCommandsAreCleaned() {
        let text = "<command-name>/review</command-name><command-args>src/App.swift</command-args>"
        #expect(SessionFixtures.parse([SessionFixtures.user(text)]).title == "/review src/App.swift")
    }

    @Test func captureMetadataAndLatestBranch() {
        let summary = SessionFixtures.parse([
            SessionFixtures.user("one", cwd: "/work/alpha", branch: "main"),
            SessionFixtures.user("two", cwd: "/work/other", branch: "feature/x"),
        ])
        #expect(summary.cwd == "/work/alpha")
        #expect(summary.branch == "feature/x")
        #expect(summary.started == Date(timeIntervalSince1970: 1_767_323_045.678))
    }

    @Test func lastActivityFollowsTheLastMeaningfulEntry() {
        let prompt = SessionFixtures.user("go")
        #expect(SessionFixtures.parse([prompt]).lastActivity == .userPrompt)
        #expect(SessionFixtures.parse([prompt, SessionFixtures.toolUse()]).lastActivity == .toolPending)
        #expect(SessionFixtures.parse([prompt, SessionFixtures.toolUse(), SessionFixtures.toolResult()]).lastActivity == .toolResult)
        #expect(SessionFixtures.parse([prompt, SessionFixtures.assistant("Done.")]).lastActivity == .assistantReply)
        #expect(
            SessionFixtures.parse([prompt, SessionFixtures.assistant("Done."), SessionFixtures.user("<local-command-stdout>x")]).lastActivity
                == .assistantReply)
    }

    @Test func lastAssistantTextIsTrimmedToLimit() {
        let long = String(repeating: "a", count: 900)
        let summary = SessionFixtures.parse([SessionFixtures.assistant("  " + long + "  ")])
        #expect(summary.lastAssistantText.count == TranscriptParser.maximumAssistantTextLength + 1)
        #expect(summary.lastAssistantText.hasSuffix("…"))
    }

    @Test func malformedLinesAreIgnored() {
        let summary = SessionFixtures.parse(["{not json \"user\"", "", "{\"type\":\"user\"", SessionFixtures.user("still works")])
        #expect(summary.title == "still works")
    }
}
