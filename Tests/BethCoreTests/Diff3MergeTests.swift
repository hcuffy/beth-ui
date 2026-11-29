import Testing

@testable import BethCore

struct Diff3MergeTests {
    private func kinds(_ base: [String], _ ours: [String], _ theirs: [String]) -> [MergeChunkKind] {
        Diff3Merge.chunks(base: base, ours: ours, theirs: theirs).map(\.kind)
    }

    @Test func nonConflictingChangesOnBothSides() {
        let chunks = Diff3Merge.chunks(base: ["a", "b", "c", "d", "e"], ours: ["A", "b", "c", "d", "e"], theirs: ["a", "b", "c", "d", "E"])
        #expect(chunks.map(\.kind) == [.oursOnly, .unchanged, .theirsOnly])
        #expect(chunks[1].base == ["b", "c", "d"])
        #expect(chunks[0].ours == ["A"])
        #expect(chunks[2].theirs == ["E"])
    }

    @Test func sameChangeOnBothSidesIsNotAConflict() {
        #expect(kinds(["a", "b", "c"], ["a", "X", "c"], ["a", "X", "c"]) == [.unchanged, .bothSame, .unchanged])
    }

    @Test func differentChangesToTheSameLineConflict() {
        let chunks = Diff3Merge.chunks(base: ["a", "b", "c"], ours: ["a", "X", "c"], theirs: ["a", "Y", "c"])
        #expect(chunks.map(\.kind) == [.unchanged, .conflict, .unchanged])
        #expect(chunks[1].base == ["b"] && chunks[1].ours == ["X"] && chunks[1].theirs == ["Y"])
    }

    @Test func adjacentEditsConflict() {
        #expect(kinds(["a", "b", "c", "d"], ["a", "B", "c", "d"], ["a", "b", "C", "d"]) == [.unchanged, .conflict, .unchanged])
    }

    @Test func conflictAtStartAndEnd() {
        #expect(kinds(["a", "b", "c"], ["X", "b", "c"], ["Y", "b", "c"]) == [.conflict, .unchanged])
        #expect(kinds(["a", "b", "c"], ["a", "b", "X"], ["a", "b", "Y"]) == [.unchanged, .conflict])
    }

    @Test func emptyBaseWithDifferentAdditionsConflicts() {
        #expect(kinds([], ["a"], ["b"]) == [.conflict])
        #expect(kinds([], ["a"], ["a"]) == [.bothSame])
        #expect(kinds([], [], []).isEmpty)
    }

    @Test func insertionsAtDifferentPlacesMergeCleanly() {
        let chunks = Diff3Merge.chunks(base: ["a", "b"], ours: ["a", "x", "b"], theirs: ["a", "b", "y"])
        #expect(chunks.map(\.kind) == [.unchanged, .oursOnly, .unchanged, .theirsOnly])
    }

    @Test func deletionOnOneSideAndEditOnTheOtherConflicts() {
        #expect(kinds(["a", "b", "c"], ["a", "c"], ["a", "B", "c"]) == [.unchanged, .conflict, .unchanged])
    }

    @Test func deletionOnOneSideAloneIsOneSided() {
        #expect(kinds(["a", "b", "c"], ["a", "c"], ["a", "b", "c"]) == [.unchanged, .oursOnly, .unchanged])
    }

    @Test func identicalFilesAreOneUnchangedChunk() {
        #expect(kinds(["a", "b"], ["a", "b"], ["a", "b"]) == [.unchanged])
    }
}
