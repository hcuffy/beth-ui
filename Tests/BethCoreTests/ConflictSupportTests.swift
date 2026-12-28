import Foundation
import Testing

@testable import BethCore

struct ConflictSupportTests {
    @Test func markersAreDetectedAtLineStart() {
        #expect(ConflictMarkers.containsMarkers(in: "a\n<<<<<<< HEAD\nx\n=======\ny\n>>>>>>> branch\n"))
        #expect(ConflictMarkers.containsMarkers(in: "a\r\n=======\r\n"))
        #expect(ConflictMarkers.containsMarkers(in: ">>>>>>>\n"))
        #expect(!ConflictMarkers.containsMarkers(in: "a\n  <<<<<<< indented\nx = \"=======\"\n<<<<<<<<< eight\n"))
        #expect(!ConflictMarkers.containsMarkers(in: ""))
    }

    @Test func mergeLabelsNameBranches() {
        let labels = ConflictLabels.make(ConflictLabelContext(operation: .merge, currentBranch: "main", incomingName: "feature/login"))
        #expect(labels.ours == "Your branch (main)")
        #expect(labels.theirs == "Incoming (feature/login)")
    }

    @Test func rebaseLabelsAreSwapped() {
        let commit = CommitSummary(hash: String(repeating: "a", count: 40), shortHash: "aaaaaaa", subject: "Add login")
        let labels = ConflictLabels.make(
            ConflictLabelContext(operation: .rebase, currentBranch: "feature", upstreamName: "origin/main", commit: commit))
        #expect(labels.ours == "Upstream (origin/main)")
        #expect(labels.theirs == "Your commit (aaaaaaa Add login)")
    }

    @Test func cherryPickAndRevertLabels() {
        let commit = CommitSummary(hash: String(repeating: "b", count: 40), shortHash: "bbbbbbb", subject: "Fix")
        #expect(
            ConflictLabels.make(ConflictLabelContext(operation: .cherryPick, currentBranch: "main", commit: commit)).theirs
                == "Cherry-pick (bbbbbbb Fix)")
        #expect(ConflictLabels.make(ConflictLabelContext(operation: .revert, currentBranch: "main", commit: commit)).theirs == "Revert (bbbbbbb Fix)")
    }

    @Test func mergedNameIsReadFromTheMergeMessage() {
        #expect(ConflictContextReader.mergedName(fromMessage: "Merge branch 'feature/x' into main\n\n# Conflicts:") == "feature/x")
        #expect(ConflictContextReader.mergedName(fromMessage: "Merge remote-tracking branch 'origin/dev'") == "origin/dev")
        #expect(ConflictContextReader.mergedName(fromMessage: "Something else") == nil)
    }

    @Test func branchNamesAreValidated() {
        for valid in ["main", "feature/login", "release-1.2", "a_b"] {
            #expect(GitRefValidator.isValidBranchName(valid))
        }
        for invalid in [
            "", "-x", "--force", "a..b", "a b", "a~1", "a^", "a:b", "a?", "a*", "a[", "a\\b", "x.lock", "a/", "/a", "a//b", "a@{u}", "@", "a.",
            ".hidden", "a/.b",
        ] {
            #expect(!GitRefValidator.isValidBranchName(invalid), "\(invalid)")
        }
    }

    @Test func hashesAndResetTargetsAreValidated() {
        #expect(GitRefValidator.isValidCommitHash("abc1234"))
        #expect(GitRefValidator.isValidCommitHash(String(repeating: "f", count: 40)))
        #expect(!GitRefValidator.isValidCommitHash("abc"))
        #expect(!GitRefValidator.isValidCommitHash("--hard"))
        #expect(!GitRefValidator.isValidCommitHash("ghijklm"))
        #expect(GitRefValidator.isValidResetTarget("HEAD"))
        #expect(GitRefValidator.isValidResetTarget("HEAD~3"))
        #expect(!GitRefValidator.isValidResetTarget("HEAD~"))
        #expect(!GitRefValidator.isValidResetTarget("HEAD~x"))
        #expect(!GitRefValidator.isValidResetTarget("-h"))
        #expect(!GitRefValidator.isValidResetTarget("main"))
    }

    @Test func eachOperationStateIsDetected() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cases: [(String, RepositoryOperation?, Bool)] = [
            ("MERGE_HEAD", .merge, false), ("CHERRY_PICK_HEAD", .cherryPick, false), ("REVERT_HEAD", .revert, false), ("rebase-merge", .rebase, true),
            ("rebase-apply", .rebase, true), ("rebase-apply/applying", nil, true),
        ]
        for (name, expected, isDirectory) in cases {
            try? FileManager.default.removeItem(at: directory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(name)
            if isDirectory {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try Data().write(to: url)
            }
            #expect(RepositoryOperationDetector.detect(gitDirectory: directory.path) == expected, "\(name)")
        }
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(RepositoryOperationDetector.detect(gitDirectory: directory.path) == nil)
    }

    @Test func worktreeGitFileIsResolved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let gitDirectory = root.appendingPathComponent("main/.git/worktrees/wt")
        let worktree = root.appendingPathComponent("wt")
        try FileManager.default.createDirectory(at: gitDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: worktree, withIntermediateDirectories: true)
        try Data("gitdir: \(gitDirectory.path)\n".utf8).write(to: worktree.appendingPathComponent(".git"))
        try Data().write(to: gitDirectory.appendingPathComponent("MERGE_HEAD"))
        #expect(RepositoryOperationDetector.detect(repositoryPath: worktree.path) == .merge)
    }

    @Test func queryOutputIsParsed() {
        let hash = String(repeating: "a", count: 40)
        #expect(
            GitQueryParser.parseCommits("\(hash)\taaaaaaa\tFix: a\ttab\nbroken line\n") == [
                CommitSummary(hash: hash, shortHash: "aaaaaaa", subject: "Fix: a\ttab")
            ])
        #expect(GitQueryParser.parseStashes("stash@{0}\tWIP on main: abc\nstash@{1}\tOn main: msg\n").map(\.index) == [0, 1])
        let unmerged =
            "100644 aaa 1\ta.txt\0100644 bbb 2\ta.txt\0100644 ccc 3\ta.txt\0100644 ddd 2\tb.txt\0100644 eee 3\tb.txt\0100644 fff 1\tc.txt\0100644 ggg 3\tc.txt\0"
        #expect(GitQueryParser.parseUnmerged(unmerged).map(\.kind) == [.bothModified, .bothAdded, .deletedByUs])
    }

    @Test func actionArgumentsAreArgvOnlyAndValidated() throws {
        #expect(try GitAction.pull.arguments() == ["pull", "--no-autostash", "--ff-only"])
        #expect(try GitAction.pullRebase.arguments() == ["pull", "--no-autostash", "--rebase"])
        #expect(
            try GitAction.pushToOrigin(branch: "feature/x").arguments() == ["push", "-u", "origin", "refs/heads/feature/x:refs/heads/feature/x"])
        #expect(throws: GitActionError.missingUpstream) { try GitAction.push.arguments() }
        #expect(
            try GitAction.stash(StashRequest(message: " wip ", includesUntracked: true)).arguments() == [
                "stash", "push", "--include-untracked", "-m", "wip",
            ])
        #expect(try GitAction.stashDrop(index: 2).arguments() == ["stash", "drop", "stash@{2}"])
        #expect(try GitAction.resetHard(target: "HEAD~1").arguments() == ["reset", "--hard", "--end-of-options", "HEAD~1"])
        #expect(try GitAction.continueOperation(.cherryPick).arguments() == ["cherry-pick", "--continue"])
        #expect(throws: GitActionError.invalidBranch("--force")) { try GitAction.pushToOrigin(branch: "--force").arguments() }
        #expect(throws: GitActionError.invalidTarget("-h")) { try GitAction.resetSoft(target: "-h").arguments() }
        #expect(throws: GitActionError.invalidStashIndex(-1)) { try GitAction.stashPop(index: -1).arguments() }
        #expect(GitAction.pull.timeout == 120 && GitAction.stash(StashRequest()).timeout == 30)
    }

    @Test func userEnvironmentNeverPromptsAndKeepsExistingSshCommand() {
        let defaults = GitInvocation.userEnvironment(inherited: [:])
        #expect(defaults["GIT_TERMINAL_PROMPT"] == "0")
        #expect(defaults["GIT_SSH_COMMAND"] == "ssh -o BatchMode=yes")
        #expect(defaults["GIT_EDITOR"] == "true")
        #expect(GitInvocation.userEnvironment(inherited: ["GIT_SSH_COMMAND": "ssh -i key"])["GIT_SSH_COMMAND"] == "ssh -i key")
        let request = GitInvocation.userRequest(["pull"], path: "/tmp", inherited: [:])
        #expect(!request.arguments.contains { $0.contains("hooksPath") })
    }

    @Test func authenticationFailuresAreRecognised() {
        #expect(GitInvocation.isAuthenticationFailure("fatal: could not read Username for 'https://host': terminal prompts disabled"))
        #expect(GitInvocation.isAuthenticationFailure("git@host: Permission denied (publickey)."))
        #expect(!GitInvocation.isAuthenticationFailure("error: failed to push some refs"))
    }
}
