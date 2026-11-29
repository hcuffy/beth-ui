import Foundation
import Testing

@testable import BethCore

struct InsightGitLogParserTests {
    @Test func parsesSubjectsDatesAndFilesWithSpaces() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let commits = [
            InsightGitFixtureCommit(hoursAgo: 1, subject: "Fix: \"quotes\" | pipes \u{2603}", files: ["Sources/My File.swift", "a/b.txt"]),
            InsightGitFixtureCommit(hoursAgo: 2, subject: "Second", files: []),
        ]
        let parsed = InsightGitLogParser.parse(InsightGitLogText.output(commits, now: now))
        #expect(parsed.count == 2)
        #expect(parsed[0].subject == "Fix: \"quotes\" | pipes \u{2603}")
        #expect(parsed[0].files == ["Sources/My File.swift", "a/b.txt"])
        #expect(parsed[0].date == Date(timeIntervalSince1970: 1_800_000_000 - 3600))
        #expect(parsed[1].files.isEmpty)
    }

    @Test func ignoresGarbageAndEmptyOutput() {
        #expect(InsightGitLogParser.parse("").isEmpty)
        #expect(InsightGitLogParser.parse("\u{1e}not-a-number\u{1f}Subject\n").isEmpty)
        #expect(InsightGitLogParser.parse("random text without separators").isEmpty)
    }

    @Test func stripsQuotesGitAddsAroundOddPaths() {
        let parsed = InsightGitLogParser.parse("\u{1e}1800000000\u{1f}Fix it\n\n\"odd name.txt\"\n")
        #expect(parsed.first?.files == ["odd name.txt"])
    }

    @Test func fixupGroupsMatchWholeWordsOnly() {
        #expect(InsightGitFixtureGroups.group("Fix lint warnings") == .lint)
        #expect(InsightGitFixtureGroups.group("Swift format pass") == .format)
        #expect(InsightGitFixtureGroups.group("Fix typo in readme") == .typo)
        #expect(InsightGitFixtureGroups.group("fixup! earlier commit") == .fixup)
        #expect(InsightGitFixtureGroups.group("Add information panel") == nil)
        #expect(InsightGitFixtureGroups.group("Add platform support") == nil)
    }
}

enum InsightGitFixtureGroups {
    static func group(_ subject: String) -> InsightGitFixupGroup? { InsightGitFixupGroup.group(for: subject) }
}
