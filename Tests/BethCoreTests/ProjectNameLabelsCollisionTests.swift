import BethCore
import Foundation
import Testing

struct ProjectNameLabelsCollisionTests {
    private func repository(_ path: String) -> GitRepository {
        GitRepository(
            path: path,
            status: GitStatusSummary(branchName: "main", isDetached: false, changedFileCount: 0),
            listings: GitRepositoryListings(branches: [], worktrees: [])
        )
    }

    @Test func uniqueNamesGetNoLabel() {
        let labels = ProjectNameLabels.parentLabels(for: [repository("/work/org/api"), repository("/work/org/web")])
        #expect(labels.isEmpty)
    }

    @Test func collidingNamesGetParentFolder() {
        let labels = ProjectNameLabels.parentLabels(for: [
            repository("/work/alpha/api"), repository("/work/beta/api"), repository("/work/beta/web"),
        ])
        #expect(labels == ["/work/alpha/api": "alpha", "/work/beta/api": "beta"])
    }

    @Test func labelGrowsWhenParentsCollide() {
        let labels = ProjectNameLabels.parentLabels(for: [repository("/work/one/shared/api"), repository("/work/two/shared/api")])
        #expect(labels == ["/work/one/shared/api": "one/shared", "/work/two/shared/api": "two/shared"])
    }
}
