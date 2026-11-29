import Foundation

public enum PluginFrontmatter {
    public static let valueLimit = 300
    private static let blockMarkers: Set<String> = [">", "|", ">-", "|-", ">+", "|+"]

    public static func parse(_ text: String) -> [String: String] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: Self.byteOrderMark) == "---" else {
            return [:]
        }
        var result: [String: String] = [:]
        var index = 1
        while index < lines.count {
            let line = lines[index]
            index += 1
            if line.trimmingCharacters(in: .whitespaces) == "---" { return result }
            guard let colon = line.firstIndex(of: ":"), !line.hasPrefix(" "), !line.hasPrefix("\t") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            guard isValidKey(key) else { continue }
            var value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if blockMarkers.contains(value) {
                var parts: [String] = []
                while index < lines.count, lines[index].hasPrefix(" ") || lines[index].hasPrefix("\t") {
                    parts.append(lines[index].trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                value = parts.joined(separator: " ")
            }
            result[key] = clean(value)
        }
        return [:]
    }

    public static func clean(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespaces)
        if value.count >= 2, let quote = value.first, quote == "\"" || quote == "'", value.last == quote {
            value = String(value.dropFirst().dropLast())
        }
        return String(ControlCharacterSanitizer.singleLine(value).prefix(valueLimit))
    }

    private static let byteOrderMark = CharacterSet(charactersIn: "\u{FEFF}")

    private static func isValidKey(_ key: String) -> Bool {
        !key.isEmpty && key.count <= 60 && key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }
}
