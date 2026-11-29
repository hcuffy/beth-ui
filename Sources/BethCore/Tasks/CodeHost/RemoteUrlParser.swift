import Foundation

public enum RemoteUrlParser {
    public static func parse(_ text: String) -> RemoteRepository? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        return trimmed.contains("://") ? parseUrl(trimmed) : parseScp(trimmed)
    }

    private static func parseUrl(_ text: String) -> RemoteRepository? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["https", "http", "ssh", "git"].contains(scheme),
            let host = url.host, url.password == nil
        else { return nil }
        if url.user != nil, scheme == "https" || scheme == "http" { return nil }
        return make(host: host, path: url.path)
    }

    private static func parseScp(_ text: String) -> RemoteRepository? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let account = text[..<colon]
        guard !account.contains("/"), !account.contains(":") else { return nil }
        let host = account.split(separator: "@", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        let path = String(text[text.index(after: colon)...])
        guard !path.contains("@") else { return nil }
        return make(host: host, path: path)
    }

    private static func make(host: String, path: String) -> RemoteRepository? {
        var cleaned = path.split(separator: "/").joined(separator: "/")
        if cleaned.hasSuffix(".git") { cleaned.removeLast(4) }
        let components = cleaned.split(separator: "/")
        guard !host.isEmpty, !host.contains("@"), components.count >= 2, !components.contains("..") else { return nil }
        return RemoteRepository(host: host.lowercased(), path: cleaned)
    }
}

public struct RemoteSourceConfiguration: Equatable, Sendable {
    public var githubBaseUrl: String?
    public var gitlabBaseUrl: String?

    public init(githubBaseUrl: String? = nil, gitlabBaseUrl: String? = nil) {
        self.githubBaseUrl = githubBaseUrl
        self.gitlabBaseUrl = gitlabBaseUrl
    }
}

public enum RemoteSourceMatcher {
    public static func source(for remote: RemoteRepository, configuration: RemoteSourceConfiguration) -> TaskSource? {
        if matches(remote.host, base: configuration.githubBaseUrl) { return .github }
        if matches(remote.host, base: configuration.gitlabBaseUrl) { return .gitlab }
        return nil
    }

    private static func matches(_ host: String, base: String?) -> Bool {
        guard let base, let url = try? TaskHttpStatus.validatedBaseUrl(base), let baseHost = url.host?.lowercased() else { return false }
        if baseHost == "github.com" || baseHost == "www.github.com" { return host == "github.com" || host == "www.github.com" }
        return host == baseHost
    }
}
