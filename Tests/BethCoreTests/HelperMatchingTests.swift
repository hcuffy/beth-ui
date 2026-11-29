import Foundation
import Testing

@testable import BethCore

struct HelperMatchingTests {
    private func snapshot(id: String, cwd: String, live: Bool = true) -> SessionSnapshot {
        SessionSnapshot(session: SessionFixtures.session(id: id, cwd: cwd), status: .working, isLive: live, paneId: nil)
    }

    private func repository(_ path: String) -> GitRepository {
        GitRepository(
            path: path, status: GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: 0),
            listings: GitRepositoryListings(branches: [], worktrees: []))
    }

    @Test func jumpMatchesTitleOrProjectCaseInsensitivelyAndSkipsFinishedSessions() {
        let snapshots = [
            snapshot(id: SessionFixtures.firstId, cwd: "/work/old", live: false),
            snapshot(id: SessionFixtures.secondId, cwd: "/work/Alpha"),
            snapshot(id: SessionFixtures.thirdId, cwd: "/work/alphabet"),
        ]
        #expect(HelperMatching.session(named: "ALPHA", in: snapshots)?.id == SessionFixtures.secondId)
        #expect(HelperMatching.session(named: "old", in: snapshots) == nil)
        #expect(HelperMatching.session(named: "fix the", in: snapshots)?.id == SessionFixtures.secondId)
        #expect(HelperMatching.session(named: "zzz", in: snapshots) == nil)
        #expect(HelperMatching.session(named: " ", in: snapshots) == nil)
    }

    @Test func openPrefersExactThenPrefix() {
        let repositories = [repository("/p/beth-docs"), repository("/p/Beth"), repository("/p/other")]
        #expect(HelperMatching.repository(named: "beth", in: repositories)?.path == "/p/Beth")
        #expect(HelperMatching.repository(named: "bet", in: repositories)?.path == "/p/beth-docs")
        #expect(HelperMatching.repository(named: "docs", in: repositories) == nil)
    }

    @Test func startFindsTaskByIdentifierCaseInsensitivelyPreferringIssues() {
        let request = InboxFixtures.workItem(kind: .changeRequest, number: 7)
        var issue = InboxFixtures.workItem(source: .linear, kind: .issue, number: 1)
        issue.identifier = "abc-7"
        var other = InboxFixtures.workItem(kind: .changeRequest, number: 8)
        other.identifier = "ABC-7"
        #expect(HelperMatching.task(identifier: "ABC-7", in: [other, issue])?.kind == .issue)
        #expect(HelperMatching.task(identifier: "!7", in: [request])?.identifier == "!7")
        #expect(HelperMatching.task(identifier: "NOPE-1", in: [issue]) == nil)
    }

    @Test func formatterLinesAreFlatAndHideSlackTextByDefault() {
        let lines = HelperFormatter.agents([snapshot(id: SessionFixtures.firstId, cwd: "/work/alpha")])
        #expect(lines == ["Working · Fix the build · alpha"])
        #expect(HelperFormatter.agents([]) == ["No agents running."])
        #expect(HelperFormatter.tasks([]) == ["No tasks."])
        guard case .mention(let mention) = InboxFixtures.mention(), case .conversation(let conversation) = InboxFixtures.conversation() else {
            Issue.record("fixtures changed")
            return
        }
        let hidden = HelperFormatter.slack(conversations: [conversation], mentions: [mention], showsPreview: false)
        #expect(hidden.count == 2)
        #expect(!hidden.joined().contains("ping"))
        #expect(HelperFormatter.slack(conversations: [], mentions: [mention], showsPreview: true).joined().contains("ping"))
        #expect(HelperFormatter.slack(conversations: [], mentions: [], showsPreview: false) == ["No unread Slack messages."])
    }
}
