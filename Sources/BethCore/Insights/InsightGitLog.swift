import Foundation

struct InsightGitCommit: Equatable, Sendable {
    var date: Date
    var subject: String
    var files: [String]
}

struct InsightGitRepositoryLog: Equatable, Sendable {
    var name: String
    var commits: [InsightGitCommit]
}

enum InsightGitLogParser {
    static let format = "--format=%x1e%ct%x1f%s"
    private static let recordSeparator = "\u{1e}"
    private static let fieldSeparator: Character = "\u{1f}"

    static func parse(_ output: String) -> [InsightGitCommit] {
        output.components(separatedBy: recordSeparator).compactMap { record in
            var lines = record.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard !lines.isEmpty else { return nil }
            let header = lines.removeFirst()
            let fields = header.split(separator: fieldSeparator, maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2, let seconds = TimeInterval(fields[0]) else { return nil }
            let files = lines.map { unquoted($0.trimmingCharacters(in: .newlines)) }.filter { !$0.isEmpty }
            return InsightGitCommit(date: Date(timeIntervalSince1970: seconds), subject: String(fields[1]), files: files)
        }
    }

    private static func unquoted(_ path: String) -> String {
        guard path.count >= 2, path.hasPrefix("\""), path.hasSuffix("\"") else { return path }
        return String(path.dropFirst().dropLast())
    }
}
