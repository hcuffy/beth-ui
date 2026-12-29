import Foundation
import Testing

@testable import BethCore

struct ProjectsGitViewTextTests {
    @Test func actionButtonsWrapInsteadOfShrinking() {
        let sizes = Array(repeating: CGSize(width: 100, height: 20), count: 4)
        let narrow = RowArrangement(sizes: sizes, width: 250, spacing: 10)
        #expect(narrow.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 110, y: 0), CGPoint(x: 0, y: 30), CGPoint(x: 110, y: 30)])
        #expect(narrow.size == CGSize(width: 210, height: 50))
        #expect(RowArrangement(sizes: sizes, width: .infinity, spacing: 10).size == CGSize(width: 430, height: 20))
    }

    @Test func countsReadInSingularAndPlural() {
        #expect(CountPhrase.changedFiles(1) == "1 changed file")
        #expect(CountPhrase.changedFiles(2) == "2 changed files")
        #expect(CountPhrase.commitsAhead(1) == "1 commit ahead")
        #expect(CountPhrase.commitsBehind(1) == "1 commit behind")
        #expect(CountPhrase.commitsBehind(0) == "0 commits behind")
    }

    @Test(arguments: [
        ("fatal: Not possible to fast-forward, aborting.", "Your branch and its upstream have diverged. Try Pull (rebase)."),
        ("fatal: Could not read from remote repository.", "Git could not reach the remote. Check your network connection."),
        ("something unexpected", "Git reported an error."),
    ])
    func failuresCarryAPlainSummary(message: String, summary: String) {
        #expect(GitActionFailure(message: message, needsCredentials: false).summary == summary)
    }
}
