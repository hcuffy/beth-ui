import Foundation

public enum SlackMarkup {
    public static let textLimit = 300

    public static func mentionedUserIds(in text: String) -> [String] {
        var ids: [String] = []
        for token in tokens(in: text) where token.hasPrefix("@") {
            let id = String(token.dropFirst().prefix { $0 != "|" })
            if !id.isEmpty, !ids.contains(id) { ids.append(id) }
        }
        return ids
    }

    public static func plainText(_ text: String, names: [String: String] = [:]) -> String {
        var result = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "<") {
            result += rest[..<open]
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: ">") else {
                rest = rest[open...]
                break
            }
            result += replacement(for: String(rest[afterOpen..<close]), names: names)
            rest = rest[rest.index(after: close)...]
        }
        result += rest
        return clean(decodeEntities(result))
    }

    static func tokens(in text: String) -> [String] {
        var found: [String] = []
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "<") {
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: ">") else { break }
            found.append(String(rest[afterOpen..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return found
    }

    private static func replacement(for token: String, names: [String: String]) -> String {
        let parts = token.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let target = String(parts.first ?? "")
        let label = parts.count > 1 ? String(parts[1]) : ""
        if target.hasPrefix("@") {
            let id = String(target.dropFirst())
            if let name = names[id] { return "@" + name }
            return label.isEmpty ? "@someone" : "@" + label
        }
        if target.hasPrefix("#") { return label.isEmpty ? "#channel" : "#" + label }
        if target.hasPrefix("!") { return special(target: target, label: label) }
        if !label.isEmpty { return label }
        return target.hasPrefix("mailto:") ? String(target.dropFirst("mailto:".count)) : target
    }

    private static func special(target: String, label: String) -> String {
        if !label.isEmpty { return label.hasPrefix("@") ? label : "@" + label }
        let name = target.dropFirst().prefix { $0 != "^" }
        return "@" + name
    }

    private static func decodeEntities(_ text: String) -> String {
        text.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func clean(_ text: String) -> String {
        let sanitized = ControlCharacterSanitizer.sanitized(text).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(sanitized.prefix(textLimit))
    }
}
