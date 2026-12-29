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
        #expect(CountPhrase.commits(1) == "1 commit")
        #expect(CountPhrase.openConflicts(1) == "1 conflict is still open and keeps the base text.")
        #expect(CountPhrase.openConflicts(2) == "2 conflicts are still open and keep the base text.")
    }

    @Test(arguments: [
        ("fatal: Not possible to fast-forward, aborting.", "Your branch and its upstream have diverged. Try Pull (rebase)."),
        ("fatal: Could not read from remote repository.", "Git could not use the remote. Check its address, your access and your network."),
        (
            "remote: Repository not found.\nfatal: unable to access 'x': The requested URL returned error: 404",
            "Git could not find the remote repository. Check the remote address."
        ),
        (
            "fatal: unable to access 'x': The requested URL returned error: 403",
            "The remote refused access. Check that your account may use this repository."
        ),
        ("fatal: unable to access 'x': SSL certificate problem: expired", "Git could not verify the server's certificate."),
        ("git did not finish within 30 seconds and was stopped.", "Git took too long and was stopped."),
        ("something unexpected", "Git reported an error."),
    ])
    func failuresCarryAPlainSummary(message: String, summary: String) {
        #expect(GitActionFailure(message: message, needsCredentials: false).summary == summary)
    }
}
