import BethCore
import Foundation
import Testing

struct GitOutputParserTests {
    @Test func cleanStatusHasNoChanges() {
        let summary = GitOutputParser.parseStatus(GitFixtures.cleanStatus)
        #expect(summary.branchName == "main")
        #expect(summary.changedFileCount == 0)
        #expect(summary.isDetached == false)
        #expect(summary.aheadBehind == AheadBehind(ahead: 0, behind: 0))
    }

    @Test func dirtyStatusCountsChangedFilesAndIgnoresIgnored() {
        let summary = GitOutputParser.parseStatus(GitFixtures.dirtyStatus)
        #expect(summary.branchName == "feature/login")
        #expect(summary.changedFileCount == 5)
        #expect(summary.aheadBehind == AheadBehind(ahead: 2, behind: 3))
    }

    @Test func detachedHeadUsesShortSha() {
        let summary = GitOutputParser.parseStatus(GitFixtures.detachedStatus)
        #expect(summary.isDetached)
        #expect(summary.branchName == "abcdef1")
        #expect(summary.aheadBehind == nil)
    }

    @Test func missingUpstreamGivesNilAheadBehind() {
        let summary = GitOutputParser.parseStatus(GitFixtures.noUpstreamStatus)
        #expect(summary.branchName == "topic")
        #expect(summary.aheadBehind == nil)
    }

    @Test func emptyOutputIsHandled() {
        let summary = GitOutputParser.parseStatus("")
        #expect(summary.branchName == "HEAD")
        #expect(summary.changedFileCount == 0)
        #expect(GitOutputParser.parseBranches("").isEmpty)
        #expect(GitOutputParser.parseWorktrees("").isEmpty)
    }

    @Test func branchesParseDatesAndCurrentMarker() {
        let branches = GitOutputParser.parseBranches(GitFixtures.branches)
        #expect(branches.count == 3)
        #expect(branches[0].isCurrent)
        #expect(branches[0].lastCommitDate == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(branches[1].isCurrent == false)
    }

    @Test func sortedBranchesPutCurrentFirstThenNewest() {
        let sorted = GitOutputParser.sortedBranches(GitOutputParser.parseBranches(GitFixtures.branches).reversed())
        #expect(sorted.map(\.name) == ["main", "feature/login", "old-experiment"])
    }

    @Test func worktreesParseMultipleBlocks() {
        let worktrees = GitOutputParser.parseWorktrees(GitFixtures.worktrees)
        #expect(worktrees.count == 3)
        #expect(worktrees[0] == GitWorktree(path: "/work/alpha-service", branch: "main"))
        #expect(worktrees[1].branch == nil)
        #expect(worktrees[2].branch == "feature/login")
    }
}
