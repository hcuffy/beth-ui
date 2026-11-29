import Foundation

public enum SlackNaming {
    public static func groupMembers(fromName name: String) -> String {
        var trimmed = Substring(name)
        if trimmed.hasPrefix("mpdm-") { trimmed = trimmed.dropFirst("mpdm-".count) }
        if let dash = trimmed.lastIndex(of: "-"), trimmed[trimmed.index(after: dash)...].allSatisfy(\.isNumber),
            trimmed[trimmed.index(after: dash)...].isEmpty == false
        {
            trimmed = trimmed[..<dash]
        }
        let members = trimmed.components(separatedBy: "--").filter { !$0.isEmpty }
        return members.isEmpty ? "Group message" : members.joined(separator: ", ")
    }

    public static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "," }).prefix(2)
        let letters = words.compactMap { $0.first { $0.isLetter || $0.isNumber } }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    public static func channelLabel(name: String?, isDirect: Bool, isGroup: Bool) -> String {
        if isDirect { return "Direct message" }
        if isGroup { return "Group message" }
        let clean = ControlCharacterSanitizer.singleLine(name ?? "")
        return clean.isEmpty ? "Channel" : "#" + clean
    }
}
