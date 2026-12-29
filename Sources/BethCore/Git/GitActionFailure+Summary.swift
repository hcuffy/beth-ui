extension GitActionFailure {
    private static let summaries: [(markers: [String], text: String)] = [
        (["did not finish within"], "Git took too long and was stopped. Check your network connection."),
        (
            [
                "could not resolve host", "unable to access", "connection timed out", "connection refused", "network is unreachable",
                "could not read from remote repository",
            ],
            "Git could not reach the remote. Check your network connection."
        ),
        (["not possible to fast-forward"], "Your branch and its upstream have diverged. Try Pull (rebase)."),
        (["no tracking information"], "This branch has no upstream to pull from."),
        (
            ["would be overwritten", "you have unstaged changes", "contains uncommitted changes"],
            "Uncommitted changes are in the way. Commit or stash them first."
        ),
        (["conflict ("], "Git stopped on conflicts. Resolve them, then continue or abort."),
        (["[rejected]"], "The remote refused the push. Pull first."),
    ]

    public var summary: String {
        if needsCredentials {
            return "Git could not sign in to the remote."
        }
        let lowered = message.lowercased()
        let match = Self.summaries.first { entry in entry.markers.contains { lowered.contains($0) } }
        return match?.text ?? "Git reported an error."
    }
}
