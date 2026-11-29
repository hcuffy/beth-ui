import Foundation

public enum TaskLinkPolicy {
    public static func browserUrl(_ url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == "https",
            components.user == nil, components.password == nil,
            let host = components.host, !host.isEmpty
        else { return nil }
        return url
    }
}

public enum LinearTeamMapping {
    public static let keyLimit = 10

    public static func normalizedKey(_ text: String) -> String? {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !key.isEmpty, key.count <= keyLimit, key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return key
    }
}
