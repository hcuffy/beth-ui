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
        "GIT_NO_LAZY_FETCH": "1",
        "GIT_ALLOW_PROTOCOL": "none",
        "LC_ALL": "C",
    ]
    public static let configProbePattern =
        "^(filter\\.|include\\.|includeif\\.|core\\.(fsmonitor|hookspath|sshcommand|gitproxy|editor|pager|askpass|worktree)$|sequence\\.editor$|credential\\."
        + "|diff\\.external$|diff\\..*\\.(command|textconv)$|merge\\..*\\.driver$|gpg\\.program$|gpg\\..*\\.program$|uploadpack\\."
        + "|gpg\\.ssh\\.defaultkeycommand$|core\\.alternaterefscommand$|interactive\\.difffilter$|pager\\.|hook\\."
        + "|(difftool|mergetool)\\..*\\.cmd$|trailer\\..*\\.(command|cmd)$|gc\\.recentobjectshook$"
        + "|remote\\..*\\.(uploadpack|receivepack|vcs)$|protocol\\.(.*\\.)?allow$|url\\..*\\.(push)?insteadof$|http\\.(.*\\.)?proxy$"
        + "|http\\.(.*\\.)?(sslverify|curloptresolve|sslcainfo|sslcapath|sslcert|sslkey|extraheader|cookiefile)$|remote\\..*\\.proxy$"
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

public struct GitConfigEntry: Sendable, Equatable {
    public let scope: String
    public let key: String
    public let value: String
}

public struct GitConfigProbe: Sendable, Equatable {
    public let entries: [GitConfigEntry]
    public let fingerprint: String

    init?(output: String, untrustedScopes: Set<Substring>) throws(GitReadError) {
        var fields = output.split(separator: "\0", omittingEmptySubsequences: false)
        if fields.last?.isEmpty == true { fields.removeLast() }
        guard fields.count.isMultiple(of: 2) else { throw .commandFailed("git config printed output Beth cannot read") }
        let relevant = stride(from: 0, to: fields.count, by: 2)
            .filter { untrustedScopes.contains(fields[$0]) }
            .map { Self.entry(scope: fields[$0], pair: fields[$0 + 1]) }
        guard !relevant.isEmpty else { return nil }
        self.init(entries: relevant)
    }

    init(entries: [GitConfigEntry]) {
        self.entries = entries
        fingerprint = Digest.hex(entries.map { "\($0.scope)\0\($0.key)\n\($0.value)" }.joined(separator: "\0"))
    }

    private static func entry(scope: Substring, pair: Substring) -> GitConfigEntry {
        let parts = pair.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return GitConfigEntry(scope: String(scope), key: String(parts[0]), value: parts.count > 1 ? String(parts[1]) : "")
    }
}

enum Digest {
    static func hex(_ text: String) -> String { hex(SHA256.hash(data: Data(text.utf8))) }

    static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
}

public enum GitReadError: Error, Equatable {
    case commandFailed(String)
}
