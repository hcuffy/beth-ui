import Foundation

public enum GitQueryParser {
    public static let commitFormat = "%H%x09%h%x09%s"
    public static let stashFormat = "%gd%x09%gs"

    public static func parseCommits(_ output: String) -> [CommitSummary] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard fields.count == 3, GitRefValidator.isValidCommitHash(String(fields[0])) else { return nil }
            return CommitSummary(hash: String(fields[0]), shortHash: String(fields[1]), subject: String(fields[2]))
        }
    }

    public static func parseStashes(_ output: String) -> [StashEntry] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2, fields[0].hasPrefix("stash@{"), fields[0].hasSuffix("}"),
                let index = Int(fields[0].dropFirst(7).dropLast())
            else { return nil }
            return StashEntry(index: index, message: String(fields[1]))
        }
    }

    public static func parseUnmerged(_ output: String) -> [UnmergedFile] {
        var stages: [String: [Int: UnmergedStage]] = [:]
        var order: [String] = []
        for entry in output.split(separator: "\0") {
            let parts = entry.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let fields = parts[0].split(separator: " ")
            guard fields.count == 3, let stage = Int(fields[2]) else { continue }
            let path = String(parts[1])
            if stages[path] == nil {
                order.append(path)
            }
            stages[path, default: [:]][stage] = UnmergedStage(mode: String(fields[0]), object: String(fields[1]))
        }
        return order.map { path in
            let found = stages[path] ?? [:]
            return UnmergedFile(path: path, kind: kind(for: Set(found.keys)), stages: found)
        }
    }

    public static func parsePaths(_ output: String) -> [String] {
        output.split(separator: "\0").map(String.init).filter { !$0.isEmpty }
    }

    private static func kind(for stages: Set<Int>) -> UnmergedKind {
        if stages == [2, 3] {
            return .bothAdded
        }
        if stages == [1, 3] {
            return .deletedByUs
        }
        if stages == [1, 2] {
            return .deletedByThem
        }
        return .bothModified
    }
}
