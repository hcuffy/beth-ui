import Foundation

public enum GitOutputParser {
    public static let shortShaLength = 7
    public static let branchFormat = "%(refname:short)%09%(committerdate:unix)%09%(HEAD)"
    public static let branchNameFormat = "%(refname:short)%09%09%(HEAD)"

    public static func parseStatus(_ output: String) -> GitStatusSummary {
        var branchName = ""
        var objectId = ""
        var aheadBehind: AheadBehind?
        var changedFileCount = 0
        for line in output.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("# branch.head ") {
                branchName = String(line.dropFirst("# branch.head ".count))
            } else if line.hasPrefix("# branch.oid ") {
                objectId = String(line.dropFirst("# branch.oid ".count))
            } else if line.hasPrefix("# branch.ab ") {
                aheadBehind = parseAheadBehind(String(line.dropFirst("# branch.ab ".count)))
            } else if line.hasPrefix("1 ") || line.hasPrefix("2 ") || line.hasPrefix("u ") || line.hasPrefix("? ") {
                changedFileCount += 1
            }
        }
        let isDetached = branchName == "(detached)"
        if isDetached || branchName.isEmpty {
            branchName = objectId.isEmpty || objectId == "(initial)" ? "HEAD" : String(objectId.prefix(shortShaLength))
        }
        var summary = GitStatusSummary(branchName: branchName, isDetached: isDetached, changedFileCount: changedFileCount)
        summary.aheadBehind = aheadBehind
        return summary
    }

    public static func parseBranches(_ output: String) -> [GitBranch] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 2, !fields[0].isEmpty else {
                return nil
            }
            let date = TimeInterval(fields[1]).map { Date(timeIntervalSince1970: $0) }
            let isCurrent = fields.count > 2 && fields[2].trimmingCharacters(in: .whitespaces) == "*"
            return GitBranch(name: String(fields[0]), lastCommitDate: date, isCurrent: isCurrent)
        }
    }

    public static func parseWorktrees(_ output: String) -> [GitWorktree] {
        var worktrees: [GitWorktree] = []
        var path: String?
        var branch: String?
        func flush() {
            if let path {
                worktrees.append(GitWorktree(path: path, branch: branch))
            }
            path = nil
            branch = nil
        }
        for line in output.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            if line.hasPrefix("worktree ") {
                flush()
                path = String(line.dropFirst("worktree ".count))
            } else if line.hasPrefix("branch ") {
                branch = String(line.dropFirst("branch ".count)).replacingOccurrences(of: "refs/heads/", with: "")
            }
        }
        flush()
        return worktrees
    }

    public static func sortedBranches(_ branches: [GitBranch]) -> [GitBranch] {
        branches.sorted { left, right in
            if left.isCurrent != right.isCurrent {
                return left.isCurrent
            }
            let leftDate = left.lastCommitDate ?? .distantPast
            let rightDate = right.lastCommitDate ?? .distantPast
            if leftDate != rightDate {
                return leftDate > rightDate
            }
            return left.name < right.name
        }
    }

    private static func parseAheadBehind(_ text: String) -> AheadBehind? {
        let parts = text.split(separator: " ")
        guard parts.count == 2, let ahead = Int(parts[0].dropFirst()), let behind = Int(parts[1].dropFirst()) else {
            return nil
        }
        return AheadBehind(ahead: ahead, behind: behind)
    }
}
