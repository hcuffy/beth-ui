import Foundation

public enum CustomAccountValidator {
    public static let maximumNameLength = 80
    private static let tokenCharacters = Set("!#$%&'*+-.^_`|~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let localHosts: Set<String> = ["localhost", "127.0.0.1", "::1"]

    public static func nameMessage(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Enter a name." }
        if trimmed.count > maximumNameLength { return "Use at most \(maximumNameLength) characters." }
        return nil
    }

    public static func urlMessage(_ text: String) -> String? {
        guard let url = parsedUrl(text) else { return "Enter a valid URL, for example https://api.example.com." }
        guard let scheme = url.scheme?.lowercased(), let host = normalizedHost(of: url) else {
            return "Enter a valid URL, for example https://api.example.com."
        }
        if url.user != nil || url.password != nil { return "Do not put credentials in the URL." }
        switch scheme {
        case "https": return nil
        case "http": return localHosts.contains(host) ? nil : "Use https. http is only allowed for localhost, 127.0.0.1 and ::1."
        default: return "Use https."
        }
    }

    public static func parsedUrl(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let components = URLComponents(string: trimmed), let host = components.host, !host.isEmpty else {
            return nil
        }
        return components.url
    }

    public static func normalizedHost(of url: URL) -> String? {
        guard let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        return host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    }

    public static func headerNameMessage(_ name: String) -> String? {
        if name.isEmpty { return "Enter a header name." }
        guard name.allSatisfy({ tokenCharacters.contains($0) }) else {
            return "Use only letters, digits and ! # $ % & ' * + - . ^ _ ` | ~."
        }
        return nil
    }

    public static func environmentNameMessage(_ name: String) -> String? {
        guard let first = name.first else { return "Enter a variable name." }
        let isLetterOrUnderscore: (Character) -> Bool = { $0 == "_" || ($0.isASCII && $0.isLetter) }
        guard isLetterOrUnderscore(first), name.allSatisfy({ isLetterOrUnderscore($0) || ($0.isASCII && $0.isNumber) }) else {
            return "Use letters, digits and underscores, not starting with a digit."
        }
        return nil
    }

    public static func commandMessage(_ command: String) -> String? {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Enter a command." }
        if trimmed.contains(where: { $0.isNewline || $0 == "\0" }) { return "The command must be one line." }
        if trimmed.hasPrefix("/") { return nil }
        if trimmed.contains("/") { return "Use an absolute path or a command name." }
        if trimmed.contains(where: \.isWhitespace) { return "Put arguments in the arguments list, not in the command." }
        return nil
    }
}
