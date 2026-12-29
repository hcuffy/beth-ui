extension GitActionFailure {
    private static let summaries: [(markers: [String], text: String)] = [
        (["did not finish within"], "Git took too long and was stopped."),
        (
            ["repository not found", "fatal: repository '", "returned error: 404", "does not appear to be a git repository"],
            "Git could not find the remote repository. Check the remote address."
        ),
        (["returned error: 403"], "The remote refused access. Check that your account may use this repository."),
        (["ssl certificate", "server certificate"], "Git could not verify the server's certificate."),
        (
            ["could not resolve host", "connection timed out", "connection refused", "network is unreachable"],
            "Git could not reach the remote. Check your network connection."
        ),
        (
            ["unable to access", "could not read from remote repository"],
            "Git could not use the remote. Check its address, your access and your network."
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
