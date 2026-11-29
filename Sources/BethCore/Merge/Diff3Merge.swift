import Foundation

public enum MergeChunkKind: Sendable, Equatable {
    case unchanged
    case oursOnly
    case theirsOnly
    case bothSame
    case conflict
}

public struct MergeChunk: Sendable, Equatable {
    public let kind: MergeChunkKind
    public let base: [String]
    public let ours: [String]
    public let theirs: [String]

    public init(kind: MergeChunkKind, base: [String], ours: [String], theirs: [String]) {
        self.kind = kind
        self.base = base
        self.ours = ours
        self.theirs = theirs
    }
}

public enum Diff3Merge {
    public static func chunks(base: [String], ours: [String], theirs: [String]) -> [MergeChunk] {
        let oursMatch = matchedIndexes(base: base, other: ours)
        let theirsMatch = matchedIndexes(base: base, other: theirs)
        var chunks: [MergeChunk] = []
        var cursor = (base: 0, ours: 0, theirs: 0)
        var index = 0
        while index < base.count {
            guard let oursIndex = oursMatch[index], let theirsIndex = theirsMatch[index] else {
                index += 1
                continue
            }
            appendGap(
                to: &chunks,
                gap: Gap(base: base[cursor.base..<index], ours: ours[cursor.ours..<oursIndex], theirs: theirs[cursor.theirs..<theirsIndex]))
            var last = index
            while last + 1 < base.count, let nextOurs = oursMatch[last + 1], let nextTheirs = theirsMatch[last + 1],
                nextOurs == oursMatch[last].map({ $0 + 1 }), nextTheirs == theirsMatch[last].map({ $0 + 1 })
            {
                last += 1
            }
            let run = Array(base[index...last])
            chunks.append(MergeChunk(kind: .unchanged, base: run, ours: run, theirs: run))
            cursor = (last + 1, oursIndex + run.count, theirsIndex + run.count)
            index = last + 1
        }
        appendGap(to: &chunks, gap: Gap(base: base[cursor.base...], ours: ours[cursor.ours...], theirs: theirs[cursor.theirs...]))
        return chunks
    }

    private static func matchedIndexes(base: [String], other: [String]) -> [Int?] {
        var result = [Int?](repeating: nil, count: base.count)
        for block in MyersDiff.matchingBlocks(base, other) {
            for offset in 0..<block.length {
                result[block.firstStart + offset] = block.secondStart + offset
            }
        }
        return result
    }

    private struct Gap {
        let base: ArraySlice<String>
        let ours: ArraySlice<String>
        let theirs: ArraySlice<String>
    }

    private static func appendGap(to chunks: inout [MergeChunk], gap: Gap) {
        let (base, ours, theirs) = (gap.base, gap.ours, gap.theirs)
        guard !base.isEmpty || !ours.isEmpty || !theirs.isEmpty else { return }
        let kind: MergeChunkKind
        if ours == base, theirs == base {
            kind = .unchanged
        } else if ours == base {
            kind = .theirsOnly
        } else if theirs == base {
            kind = .oursOnly
        } else if ours == theirs {
            kind = .bothSame
        } else {
            kind = .conflict
        }
        chunks.append(MergeChunk(kind: kind, base: Array(base), ours: Array(ours), theirs: Array(theirs)))
    }
}
