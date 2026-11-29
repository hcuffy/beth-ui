import Foundation

public enum SlackLinkPolicy {
    public static let hostSuffix = ".slack.com"

    public static func channelLink(teamId: String, channelId: String) -> URL? {
        guard isIdentifier(teamId), isIdentifier(channelId) else { return nil }
        var components = URLComponents()
        components.scheme = "slack"
        components.host = "channel"
        components.queryItems = [URLQueryItem(name: "team", value: teamId), URLQueryItem(name: "id", value: channelId)]
        return components.url
    }

    public static func permalink(_ text: String) -> URL? {
        guard let url = URL(string: text), isPermalink(url) else { return nil }
        return url
    }

    public static func openable(_ url: URL) -> URL? {
        if isPermalink(url) { return url }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme == "slack", components.host == "channel", components.user == nil,
            let items = components.queryItems,
            let team = items.first(where: { $0.name == "team" })?.value, isIdentifier(team),
            let channel = items.first(where: { $0.name == "id" })?.value, isIdentifier(channel)
        else { return nil }
        return url
    }

    private static func isPermalink(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == "https", components.user == nil, components.password == nil,
            components.port == nil, let host = components.host?.lowercased()
        else { return false }
        return host.hasSuffix(hostSuffix) && host.count > hostSuffix.count
    }

    private static func isIdentifier(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 32 && text.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
    }
}
