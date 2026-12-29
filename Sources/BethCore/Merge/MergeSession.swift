import Foundation

public enum ChunkResolution: Sendable, Equatable {
    case acceptOurs
    case acceptTheirs
    case oursThenTheirs
    case theirsThenOurs
    case ignore
}

public enum MergeSide: Sendable, Equatable {
    case ours
    case theirs
}

public struct MergeSession: Sendable, Equatable {
    public static let maximumUnchangedChunkLines = 40

    public private(set) var chunks: [MergeChunk]
    public private(set) var resolutions: [Int: ChunkResolution] = [:]
    public private(set) var edits: [Int: [String]] = [:]
    public private(set) var proposals: [Int: AIProposal] = [:]
    public let lineEnding: LineEnding
    public let hasTrailingNewline: Bool

    private var undoStack: [Snapshot] = []
    private var lastEditedChunk: Int?

    private struct Snapshot: Sendable, Equatable {
        let resolutions: [Int: ChunkResolution]
        let edits: [Int: [String]]
        let proposals: [Int: AIProposal]
    }

    public init(base: String, ours: String, theirs: String) {
        let baseLines = TextLines(base)
        let oursLines = TextLines(ours)
        let theirsLines = TextLines(theirs)
        let merged = Diff3Merge.chunks(base: baseLines.lines, ours: oursLines.lines, theirs: theirsLines.lines)
        chunks = Self.splittingUnchanged(merged)
        let reference = oursLines.lines.isEmpty && !oursLines.hasTrailingNewline ? theirsLines : oursLines
        lineEnding = reference.lineEnding
        hasTrailingNewline = Self.mergedTrailingNewline(base: baseLines, ours: oursLines, theirs: theirsLines)
    }

    public var canUndo: Bool { !undoStack.isEmpty }

    public var unresolvedConflictIndexes: [Int] {
        chunks.indices.filter { chunks[$0].kind == .conflict && !isResolved($0) }
    }

    public var unresolvedConflictCount: Int { unresolvedConflictIndexes.count }

    public var pendingNonConflictingIndexes: [Int] {
        chunks.indices.filter { chunks[$0].kind != .conflict && chunks[$0].kind != .unchanged && !isResolved($0) }
    }

    public var resultText: String {
        let lines = chunks.indices.flatMap { resultLines(of: $0) }
        return TextLines.render(lines: lines, lineEnding: lineEnding, hasTrailingNewline: hasTrailingNewline)
    }

    public func isResolved(_ index: Int) -> Bool {
        resolutions[index] != nil || edits[index] != nil
    }

    public func resultLines(of index: Int) -> [String] {
        if let edited = edits[index] {
            return edited
        }
        let chunk = chunks[index]
        guard let resolution = resolutions[index] else { return chunk.base }
        switch resolution {
        case .acceptOurs: return chunk.ours
        case .acceptTheirs: return chunk.theirs
        case .oursThenTheirs: return chunk.ours + chunk.theirs
        case .theirsThenOurs: return chunk.theirs + chunk.ours
        case .ignore: return chunk.base
        }
    }

    public func nextUnresolvedConflict(after index: Int?) -> Int? {
        let indexes = unresolvedConflictIndexes
        guard let first = indexes.first else { return nil }
        guard let index else { return first }
        return indexes.first { $0 > index } ?? first
    }

    public func previousUnresolvedConflict(before index: Int?) -> Int? {
        let indexes = unresolvedConflictIndexes
        guard let last = indexes.last else { return nil }
        guard let index else { return last }
        return indexes.last { $0 < index } ?? last
    }

    public mutating func resolve(_ index: Int, as resolution: ChunkResolution) {
        guard chunks.indices.contains(index), chunks[index].kind != .unchanged else { return }
        recordUndo()
        resolutions[index] = resolution
        edits[index] = nil
        proposals[index] = nil
    }

    public mutating func applyNonConflicting() {
        let pending = pendingNonConflictingIndexes
        guard !pending.isEmpty else { return }
        recordUndo()
        for index in pending {
            resolutions[index] = chunks[index].kind == .theirsOnly ? .acceptTheirs : .acceptOurs
            edits[index] = nil
        }
    }

    public mutating func acceptWholeFile(_ side: MergeSide) {
        recordUndo()
        for index in chunks.indices where chunks[index].kind != .unchanged {
            resolutions[index] = side == .ours ? .acceptOurs : .acceptTheirs
            edits[index] = nil
            proposals[index] = nil
        }
    }

    public mutating func edit(_ index: Int, lines: [String]) {
        guard chunks.indices.contains(index), lines != resultLines(of: index) else { return }
        if lastEditedChunk != index {
            recordUndo()
        }
        lastEditedChunk = index
        edits[index] = lines
        proposals[index] = nil
    }

    public mutating func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        resolutions = snapshot.resolutions
        edits = snapshot.edits
        proposals = snapshot.proposals
        lastEditedChunk = nil
    }

    public mutating func setProposals(_ newProposals: [AIProposal]) {
        for proposal in newProposals
        where chunks.indices.contains(proposal.chunkIndex) && chunks[proposal.chunkIndex].kind == .conflict
            && !isResolved(proposal.chunkIndex)
        {
            proposals[proposal.chunkIndex] = proposal
        }
    }

    public mutating func clearProposals() {
        proposals = [:]
    }

    public mutating func acceptProposal(_ index: Int) {
        guard let proposal = proposals[index] else { return }
        recordUndo()
        edits[index] = proposal.lines
        resolutions[index] = nil
        proposals[index] = nil
    }

    public mutating func acceptAllProposals() {
        guard !proposals.isEmpty else { return }
        recordUndo()
        for (index, proposal) in proposals {
            edits[index] = proposal.lines
            resolutions[index] = nil
        }
        proposals = [:]
    }

    public mutating func rejectProposal(_ index: Int) {
        guard proposals[index] != nil else { return }
        recordUndo()
        proposals[index] = nil
    }

    private mutating func recordUndo() {
        undoStack.append(Snapshot(resolutions: resolutions, edits: edits, proposals: proposals))
        lastEditedChunk = nil
    }

    private static func splittingUnchanged(_ chunks: [MergeChunk]) -> [MergeChunk] {
        chunks.flatMap { chunk -> [MergeChunk] in
            guard chunk.kind == .unchanged, chunk.base.count > maximumUnchangedChunkLines else { return [chunk] }
            return stride(from: 0, to: chunk.base.count, by: maximumUnchangedChunkLines).map { start in
                let slice = Array(chunk.base[start..<min(start + maximumUnchangedChunkLines, chunk.base.count)])
                return MergeChunk(kind: .unchanged, base: slice, ours: slice, theirs: slice)
            }
        }
    }

    private static func mergedTrailingNewline(base: TextLines, ours: TextLines, theirs: TextLines) -> Bool {
        if ours.hasTrailingNewline == theirs.hasTrailingNewline {
            return ours.hasTrailingNewline
        }
        return ours.hasTrailingNewline == base.hasTrailingNewline ? theirs.hasTrailingNewline : ours.hasTrailingNewline
    }
}
