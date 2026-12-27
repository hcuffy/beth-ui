import CryptoKit
import Foundation

public enum GitInvocation {
    public static let executable = "/usr/bin/git"
    public static let safetyArguments = [
        "-c", "core.fsmonitor=false",
        "-c", "core.hooksPath=/dev/null",
        "-c", "core.pager=cat",
        "-c", "log.showSignature=false",
        "--no-optional-locks",
    ]
    public static let environment = [
        "GIT_OPTIONAL_LOCKS": "0",
        "GIT_TERMINAL_PROMPT": "0",
        "LC_ALL": "C",
    ]
    public static let configProbePattern =
        "^(filter\\.|include\\.|includeif\\.|core\\.(fsmonitor|hookspath|sshcommand|gitproxy|editor|pager|askpass|worktree)$|sequence\\.editor$|credential\\."
        + "|diff\\.external$|diff\\..*\\.(command|textconv)$|merge\\..*\\.driver$|gpg\\.program$|gpg\\..*\\.program$|uploadpack\\."
        + "|gpg\\.ssh\\.defaultkeycommand$|core\\.alternaterefscommand$|interactive\\.difffilter$|pager\\.|hook\\."
        + "|(difftool|mergetool)\\..*\\.cmd$|trailer\\..*\\.(command|cmd)$|gc\\.recentobjectshook$"
        + "|remote\\..*\\.(uploadpack|receivepack|vcs)$|protocol\\.(.*\\.)?allow$|url\\..*\\.(push)?insteadof$|http\\.(.*\\.)?proxy$"
        + "|submodule\\.(.*\\.update|recurse)$)"
    public static let configProbeArguments = ["config", "-z", "--show-scope", "--get-regexp", configProbePattern]
    public static let statusArguments = ["status", "--porcelain=v2", "--branch", "--ignore-submodules=all"]
    private static let untrustedScopes: Set<Substring> = ["local", "worktree"]

    public static func request(_ arguments: [String], path: String) -> CommandRequest {
        var request = CommandRequest(executable: executable, arguments: safetyArguments + arguments, workingDirectory: path)
        request.environmentOverrides = environment
        return request
    }

    public static func subcommand(of request: CommandRequest) -> String? {
        request.arguments.dropFirst(safetyArguments.count).first
    }

    public static func configProbe(from result: CommandResult) throws(GitReadError) -> GitConfigProbe? {
        switch result.exitCode {
        case 0: try GitConfigProbe(output: result.standardOutput, untrustedScopes: untrustedScopes)
        case 1: nil
        default: throw .commandFailed(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

public struct GitConfigProbe: Sendable, Equatable {
    public let fingerprint: String

    init?(output: String, untrustedScopes: Set<Substring>) throws(GitReadError) {
        var fields = output.split(separator: "\0", omittingEmptySubsequences: false)
        if fields.last?.isEmpty == true { fields.removeLast() }
        guard fields.count.isMultiple(of: 2) else { throw .commandFailed("git config printed output Beth cannot read") }
        let relevant = stride(from: 0, to: fields.count, by: 2)
            .filter { untrustedScopes.contains(fields[$0]) }
            .map { "\(fields[$0])\0\(fields[$0 + 1])" }
        guard !relevant.isEmpty else { return nil }
        let joined = relevant.joined(separator: "\0")
        fingerprint = SHA256.hash(data: Data(joined.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

public enum GitReadError: Error, Equatable {
    case commandFailed(String)
}
