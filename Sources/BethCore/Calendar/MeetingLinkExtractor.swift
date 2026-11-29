import Foundation

public struct MeetingLinkSources: Sendable {
    public let url: URL?
    public let location: String?
    public let notes: String?
}

public enum MeetingLinkExtractor {
    private static let candidatePattern = #"(?i)(?:https?|zoommtg|msteams):/{2}[^\s<>"')\]\}]+"#
    private static var meetPathPattern: Regex<Substring> { #/^/[a-z]{3}-[a-z]{4}-[a-z]{3}/?$/# }
    private static let safelinksHost = "safelinks.protection.outlook.com"
    private static let maximumUnwrapDepth = 3

    public static func firstLink(in sources: MeetingLinkSources) -> URL? {
        if let url = sources.url, let trusted = trustedLink(url) {
            return trusted
        }
        for text in [sources.location, sources.notes] {
            if let text, let trusted = firstLink(inText: text) {
                return trusted
            }
        }
        return nil
    }

    public static func firstLink(inText text: String) -> URL? {
        guard let pattern = try? Regex(candidatePattern) else { return nil }
        for match in text.matches(of: pattern) {
            let candidate = String(text[match.range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
            if let url = URL(string: candidate), let trusted = trustedLink(url) {
                return trusted
            }
        }
        return nil
    }

    public static func trustedLink(_ url: URL) -> URL? {
        trustedLink(url, unwrapDepth: 0)
    }

    private static func trustedLink(_ url: URL, unwrapDepth: Int) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.user == nil, components.password == nil,
            let scheme = components.scheme?.lowercased(),
            let host = components.host?.lowercased(), !host.isEmpty
        else { return nil }
        switch scheme {
        case "https":
            if host.hasSuffix(safelinksHost) || host == safelinksHost {
                return unwrapped(components, unwrapDepth: unwrapDepth)
            }
            return isTrustedWebLink(host: host, path: components.path.lowercased()) ? url : nil
        case "zoommtg":
            return isZoomHost(host) ? url : nil
        case "msteams":
            return isTeamsHost(host) ? url : nil
        default:
            return nil
        }
    }

    private static func unwrapped(_ components: URLComponents, unwrapDepth: Int) -> URL? {
        guard unwrapDepth < maximumUnwrapDepth,
            let value = components.queryItems?.first(where: { $0.name == "url" })?.value,
            let inner = URL(string: value)
        else { return nil }
        return trustedLink(inner, unwrapDepth: unwrapDepth + 1)
    }

    private static func isTrustedWebLink(host: String, path: String) -> Bool {
        if isTeamsHost(host) {
            return ["/l/meetup-join", "/meet/"].contains { path.hasPrefix($0) }
        }
        if host == "meet.google.com" {
            return path.wholeMatch(of: meetPathPattern) != nil
        }
        if isZoomHost(host) {
            return path.hasPrefix("/j/")
        }
        if isHost(host, equalToOrSubdomainOf: "webex.com") {
            return ["/meet", "/join", "/j.php", "/wbxmjs"].contains { path.hasPrefix($0) }
        }
        if host == "app.slack.com" {
            return path.hasPrefix("/huddle/")
        }
        if isHost(host, equalToOrSubdomainOf: "around.co") {
            return path.count > 1
        }
        return false
    }

    private static func isTeamsHost(_ host: String) -> Bool {
        host == "teams.microsoft.com" || host == "teams.live.com"
    }

    private static func isZoomHost(_ host: String) -> Bool {
        isHost(host, equalToOrSubdomainOf: "zoom.us")
    }

    private static func isHost(_ host: String, equalToOrSubdomainOf domain: String) -> Bool {
        host == domain || host.hasSuffix("." + domain)
    }
}
