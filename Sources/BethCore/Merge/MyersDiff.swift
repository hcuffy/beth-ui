import Foundation

public struct MatchBlock: Sendable, Equatable {
    public let firstStart: Int
    public let secondStart: Int
    public let length: Int
}

public enum MyersDiff {
    public static let maximumEditDistance = 3000

    public static func matchingBlocks(_ first: [String], _ second: [String]) -> [MatchBlock] {
        let identifiers = internedIdentifiers(first, second)
        let left = identifiers.first
        let right = identifiers.second
        var prefix = 0
        while prefix < left.count, prefix < right.count, left[prefix] == right[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < left.count - prefix, suffix < right.count - prefix, left[left.count - 1 - suffix] == right[right.count - 1 - suffix] {
            suffix += 1
        }
        var blocks: [MatchBlock] = []
        if prefix > 0 {
            blocks.append(MatchBlock(firstStart: 0, secondStart: 0, length: prefix))
        }
        let middleLeft = Array(left[prefix..<(left.count - suffix)])
        let middleRight = Array(right[prefix..<(right.count - suffix)])
        for block in middleBlocks(middleLeft, middleRight) {
            blocks.append(MatchBlock(firstStart: block.firstStart + prefix, secondStart: block.secondStart + prefix, length: block.length))
        }
        if suffix > 0 {
            blocks.append(MatchBlock(firstStart: left.count - suffix, secondStart: right.count - suffix, length: suffix))
        }
        return merged(blocks)
    }

    private static func internedIdentifiers(_ first: [String], _ second: [String]) -> (first: [Int], second: [Int]) {
        var table: [String: Int] = [:]
        func identifier(_ line: String) -> Int {
            if let existing = table[line] {
                return existing
            }
            table[line] = table.count
            return table.count - 1
        }
        return (first.map(identifier), second.map(identifier))
    }

    private static func merged(_ blocks: [MatchBlock]) -> [MatchBlock] {
        var result: [MatchBlock] = []
        for block in blocks where block.length > 0 {
            if let last = result.last, last.firstStart + last.length == block.firstStart, last.secondStart + last.length == block.secondStart {
                result[result.count - 1] = MatchBlock(firstStart: last.firstStart, secondStart: last.secondStart, length: last.length + block.length)
            } else {
                result.append(block)
            }
        }
        return result
    }

    private static func middleBlocks(_ left: [Int], _ right: [Int]) -> [MatchBlock] {
        let leftCount = left.count
        let rightCount = right.count
        guard leftCount > 0, rightCount > 0 else { return [] }
        let limit = min(leftCount + rightCount, maximumEditDistance)
        let offset = limit + 1
        var furthest = [Int32](repeating: 0, count: 2 * limit + 3)
        var trace: [[Int32]] = []
        var foundDistance: Int?
        search: for distance in 0...limit {
            trace.append(Array(furthest[(offset - distance)...(offset + distance)]))
            for diagonal in stride(from: -distance, through: distance, by: 2) {
                var x: Int
                if diagonal == -distance || (diagonal != distance && furthest[offset + diagonal - 1] < furthest[offset + diagonal + 1]) {
                    x = Int(furthest[offset + diagonal + 1])
                } else {
                    x = Int(furthest[offset + diagonal - 1]) + 1
                }
                var y = x - diagonal
                while x < leftCount, y < rightCount, left[x] == right[y] {
                    x += 1
                    y += 1
                }
                furthest[offset + diagonal] = Int32(x)
                if x >= leftCount, y >= rightCount {
                    foundDistance = distance
                    break search
                }
            }
        }
        guard let foundDistance else { return [] }
        return backtrack(trace: trace, distance: foundDistance, size: (leftCount, rightCount))
    }

    private static func backtrack(trace: [[Int32]], distance: Int, size: (Int, Int)) -> [MatchBlock] {
        var x = size.0
        var y = size.1
        var blocks: [MatchBlock] = []
        for step in stride(from: distance, through: 0, by: -1) {
            let snapshot = trace[step]
            let diagonal = x - y
            var previousX = 0
            var previousY = 0
            var middleX = 0
            var middleY = 0
            if step > 0 {
                let goesDown = diagonal == -step || (diagonal != step && snapshot[diagonal - 1 + step] < snapshot[diagonal + 1 + step])
                let previousDiagonal = goesDown ? diagonal + 1 : diagonal - 1
                previousX = Int(snapshot[previousDiagonal + step])
                previousY = previousX - previousDiagonal
                middleX = goesDown ? previousX : previousX + 1
                middleY = goesDown ? previousY + 1 : previousY
            }
            if x > middleX {
                blocks.append(MatchBlock(firstStart: middleX, secondStart: middleY, length: x - middleX))
            }
            x = previousX
            y = previousY
        }
        return blocks.reversed()
    }
}
