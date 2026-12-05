import Testing

@testable import BethCore

struct MyersDiffTests {
    private func longestCommonSubsequenceLength(_ first: [String], _ second: [String]) -> Int {
        var table = [[Int]](repeating: [Int](repeating: 0, count: second.count + 1), count: first.count + 1)
        for row in 1...max(first.count, 1) where row <= first.count {
            for column in 1...max(second.count, 1) where column <= second.count {
                table[row][column] =
                    first[row - 1] == second[column - 1] ? table[row - 1][column - 1] + 1 : max(table[row - 1][column], table[row][column - 1])
            }
        }
        return table[first.count][second.count]
    }

    @Test func identicalInputsMatchEverything() {
        let lines = ["a", "b", "c"]
        #expect(MyersDiff.matchingBlocks(lines, lines) == [MatchBlock(firstStart: 0, secondStart: 0, length: 3)])
    }

    @Test func emptyInputsHaveNoMatches() {
        #expect(MyersDiff.matchingBlocks([], ["a"]).isEmpty)
        #expect(MyersDiff.matchingBlocks(["a"], []).isEmpty)
        #expect(MyersDiff.matchingBlocks([], []).isEmpty)
    }

    @Test func insertionAndDeletionAreFound() {
        let blocks = MyersDiff.matchingBlocks(["a", "b", "c", "d"], ["a", "x", "c", "d", "e"])
        #expect(blocks == [MatchBlock(firstStart: 0, secondStart: 0, length: 1), MatchBlock(firstStart: 2, secondStart: 2, length: 2)])
    }

    @Test func randomInputsGiveAValidMaximalMatching() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let first = (0..<Int.random(in: 0...25, using: &generator)).map { _ in String(Int.random(in: 0..<4, using: &generator)) }
            let second = (0..<Int.random(in: 0...25, using: &generator)).map { _ in String(Int.random(in: 0..<4, using: &generator)) }
            let blocks = MyersDiff.matchingBlocks(first, second)
            var previousEnd = (0, 0)
            var total = 0
            for block in blocks {
                #expect(block.firstStart >= previousEnd.0 && block.secondStart >= previousEnd.1)
                for offset in 0..<block.length {
                    #expect(first[block.firstStart + offset] == second[block.secondStart + offset])
                }
                previousEnd = (block.firstStart + block.length, block.secondStart + block.length)
                total += block.length
            }
            #expect(total == longestCommonSubsequenceLength(first, second))
        }
    }

    @Test func largeFileWithSmallEditIsFast() {
        let first = (0..<5000).map { "line \($0)" }
        var second = first
        second[2500] = "changed"
        second.insert("added", at: 100)
        let blocks = MyersDiff.matchingBlocks(first, second)
        #expect(blocks.map(\.length).reduce(0, +) == 4999)
    }

    @Test func hugeDifferenceFallsBackWithoutCrashing() async {
        let blocks = await BlockingWork.run {
            let first = (0..<4000).map { "a\($0)" }
            let second = (0..<4000).map { "b\($0)" }
            return MyersDiff.matchingBlocks(first, second)
        }
        #expect(blocks.isEmpty)
    }
}
