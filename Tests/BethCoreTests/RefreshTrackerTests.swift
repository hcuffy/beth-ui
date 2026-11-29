import Foundation
import Testing

@testable import BethCore

struct RefreshTrackerTests {
    private func repository(_ name: String, branch: String) -> GitRepository {
        GitRepository(
            path: "/work/\(name)",
            status: GitStatusSummary(branchName: branch, isDetached: false, changedFileCount: 0),
            listings: GitRepositoryListings(branches: [], worktrees: [])
        )
    }

    @Test func secondBeginMarksDirtyAndFinishRequestsOneMorePass() {
        var tracker = RefreshTracker()
        let first = tracker.begin(path: "/work/a")
        let second = tracker.begin(path: "/work/a")
        let third = tracker.begin(path: "/work/a")
        let rerun = tracker.finishPass(path: "/work/a")
        let done = tracker.finishPass(path: "/work/a")
        let restarted = tracker.begin(path: "/work/a")
        #expect(first)
        #expect(!second)
        #expect(!third)
        #expect(rerun)
        #expect(!done)
        #expect(restarted)
    }

    @Test func staleFullScanDoesNotOverwriteNewerSingleResult() {
        var tracker = RefreshTracker()
        let fullToken = tracker.nextToken()
        let singleToken = tracker.nextToken()
        var list = tracker.apply(repository("alpha", branch: "fresh"), token: singleToken, to: [])
        list = tracker.apply(scanned: [repository("alpha", branch: "stale"), repository("beta", branch: "main")], token: fullToken, to: list)
        #expect(list.first { $0.name == "alpha" }?.currentBranch == "fresh")
        #expect(list.first { $0.name == "beta" }?.currentBranch == "main")
    }

    @Test func staleSingleResultIsDiscardedAfterNewerFullScan() {
        var tracker = RefreshTracker()
        let singleToken = tracker.nextToken()
        let fullToken = tracker.nextToken()
        var list = tracker.apply(scanned: [repository("alpha", branch: "full")], token: fullToken, to: [])
        list = tracker.apply(repository("alpha", branch: "single"), token: singleToken, to: list)
        #expect(list.map(\.currentBranch) == ["full"])
    }

    @Test func fullScanRemovesVanishedRepositoriesButKeepsNewerSingleOnes() {
        var tracker = RefreshTracker()
        let fullToken = tracker.nextToken()
        let singleToken = tracker.nextToken()
        var list = [repository("gone", branch: "main"), repository("kept", branch: "main")]
        list = tracker.apply(repository("kept", branch: "main"), token: singleToken, to: list)
        list = tracker.apply(scanned: [repository("other", branch: "main")], token: fullToken, to: list)
        #expect(list.map(\.name) == ["kept", "other"])
    }
}
