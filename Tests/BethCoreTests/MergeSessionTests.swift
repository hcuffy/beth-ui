import Testing

@testable import BethCore

struct MergeSessionTests {
    private func conflictSession() -> MergeSession {
        MergeSession(base: "1\nb\n3\n", ours: "1\nX\n3\n", theirs: "1\nY\n3\n")
    }

    @Test func unresolvedConflictShowsBase() {
        let session = conflictSession()
        #expect(session.unresolvedConflictCount == 1)
        #expect(session.resultText == "1\nb\n3\n")
    }

    @Test func eachResolutionBuildsTheResult() {
        let expectations: [(ChunkResolution, String)] = [
            (.acceptOurs, "1\nX\n3\n"), (.acceptTheirs, "1\nY\n3\n"), (.oursThenTheirs, "1\nX\nY\n3\n"),
            (.theirsThenOurs, "1\nY\nX\n3\n"), (.ignore, "1\nb\n3\n"),
        ]
        for (resolution, expected) in expectations {
            var session = conflictSession()
            session.resolve(1, as: resolution)
            #expect(session.resultText == expected)
            #expect(session.unresolvedConflictCount == 0)
        }
    }

    @Test func undoRestoresEveryStep() {
        var session = conflictSession()
        session.resolve(1, as: .acceptOurs)
        session.resolve(1, as: .acceptTheirs)
        session.undo()
        #expect(session.resultText == "1\nX\n3\n")
        session.undo()
        #expect(session.unresolvedConflictCount == 1)
        #expect(!session.canUndo)
    }

    @Test func wandAppliesOnlyNonConflictingChanges() {
        var session = MergeSession(base: "a\nb\nc\nd\ne\nf\ng\n", ours: "A\nb\nc\nd\ne\nF\ng\n", theirs: "a\nb\nc\nd\ne\nQ\nG\n")
        session.applyNonConflicting()
        #expect(session.resultText == "A\nb\nc\nd\ne\nf\ng\n")
        #expect(session.unresolvedConflictCount == 1)
        session.undo()
        #expect(session.pendingNonConflictingIndexes.count == 1)
    }

    @Test func wholeFileAcceptTakesOneSide() {
        var session = MergeSession(base: "a\nb\nc\nd\ne\n", ours: "A\nb\nc\nd\ne\n", theirs: "a\nb\nc\nd\nE\n")
        session.acceptWholeFile(.ours)
        #expect(session.resultText == "A\nb\nc\nd\ne\n")
        session.acceptWholeFile(.theirs)
        #expect(session.resultText == "a\nb\nc\nd\nE\n")
    }

    @Test func manualEditsAreKeptAndCoalescedInUndo() {
        var session = conflictSession()
        session.edit(1, lines: ["m"])
        session.edit(1, lines: ["mm"])
        #expect(session.resultText == "1\nmm\n3\n")
        #expect(session.unresolvedConflictCount == 0)
        session.undo()
        #expect(session.resultText == "1\nb\n3\n")
    }

    @Test func crlfAndTrailingNewlineAreKept() {
        var crlf = MergeSession(base: "a\r\nb\r\n", ours: "a\r\nB\r\n", theirs: "a\r\nb\r\n")
        crlf.applyNonConflicting()
        #expect(crlf.resultText == "a\r\nB\r\n")
        var noNewline = MergeSession(base: "a\nb", ours: "a\nB", theirs: "a\nb")
        noNewline.applyNonConflicting()
        #expect(noNewline.resultText == "a\nB")
        var oneSideAddsNewline = MergeSession(base: "a", ours: "a", theirs: "a\n")
        oneSideAddsNewline.applyNonConflicting()
        #expect(oneSideAddsNewline.resultText == "a\n")
    }

    @Test func conflictNavigationWraps() {
        let session = MergeSession(base: "a\nb\nc\nd\ne\n", ours: "X\nb\nc\nd\nX\n", theirs: "Y\nb\nc\nd\nY\n")
        #expect(session.unresolvedConflictIndexes == [0, 2])
        #expect(session.nextUnresolvedConflict(after: nil) == 0)
        #expect(session.nextUnresolvedConflict(after: 0) == 2)
        #expect(session.nextUnresolvedConflict(after: 2) == 0)
        #expect(session.previousUnresolvedConflict(before: 0) == 2)
    }

    @Test func largeUnchangedRunsAreSplitForDisplay() {
        let text = (0..<500).map { "line \($0)" }.joined(separator: "\n") + "\n"
        let session = MergeSession(base: text, ours: text, theirs: text)
        #expect(session.chunks.count > 10)
        #expect(session.resultText == text)
    }

    @Test func proposalAcceptRejectAndUndo() {
        var session = MergeSession(base: "a\nb\nc\nd\ne\n", ours: "X\nb\nc\nd\nX\n", theirs: "Y\nb\nc\nd\nY\n")
        session.setProposals([
            AIProposal(chunkIndex: 0, text: "XY\n", explanation: "merge"), AIProposal(chunkIndex: 2, text: "Z", explanation: "other"),
            AIProposal(chunkIndex: 1, text: "ignored", explanation: "not a conflict"),
        ])
        #expect(session.proposals.count == 2)
        session.rejectProposal(2)
        #expect(session.proposals[2] == nil)
        session.acceptProposal(0)
        #expect(session.resultText == "XY\nb\nc\nd\ne\n")
        #expect(session.unresolvedConflictIndexes == [2])
        session.undo()
        #expect(session.proposals[0] != nil)
        session.undo()
        #expect(session.proposals[2] != nil)
    }

    @Test func acceptAllProposalsIsOneUndoStep() {
        var session = MergeSession(base: "a\nb\nc\nd\ne\n", ours: "X\nb\nc\nd\nX\n", theirs: "Y\nb\nc\nd\nY\n")
        session.setProposals([AIProposal(chunkIndex: 0, text: "1", explanation: ""), AIProposal(chunkIndex: 2, text: "", explanation: "drop")])
        session.acceptAllProposals()
        #expect(session.resultText == "1\nb\nc\nd\n")
        #expect(session.unresolvedConflictCount == 0)
        session.undo()
        #expect(session.proposals.count == 2)
        #expect(session.unresolvedConflictCount == 2)
    }
}
