import Foundation

public enum McpAuthHeader {
    public static func parse(_ header: String?) -> McpAuthChallenge {
        guard let header, let parameters = bearerParameters(in: header) else { return McpAuthChallenge() }
        var challenge = McpAuthChallenge()
        if let text = parameters["resource_metadata"], let url = URL(string: text), McpAuthUrlPolicy.isAllowed(url) {
            challenge.resourceMetadata = url
        }
        if let scope = parameters["scope"] {
            let cleaned = McpAuthText.singleLine(scope, limit: 500)
            if !cleaned.isEmpty { challenge.scope = cleaned }
        }
        return challenge
    }

    private static func bearerParameters(in header: String) -> [String: String]? {
        let characters = Array(header)
        var index = 0
        while index < characters.count {
            let isBoundary = index == 0 || characters[index - 1] == "," || characters[index - 1].isWhitespace
            let end = index + 6
            if isBoundary, end <= characters.count, String(characters[index..<end]).lowercased() == "bearer",
                end == characters.count || characters[end].isWhitespace || characters[end] == ","
            {
                return parameters(in: characters, from: end)
            }
            index += 1
        }
        return nil
    }

    private static func parameters(in characters: [Character], from start: Int) -> [String: String] {
        var result: [String: String] = [:]
        var index = start
        while index < characters.count {
            while index < characters.count, characters[index].isWhitespace || characters[index] == "," { index += 1 }
            var name = ""
            while index < characters.count, !characters[index].isWhitespace, characters[index] != "=", characters[index] != "," {
                name.append(characters[index])
                index += 1
            }
            while index < characters.count, characters[index].isWhitespace { index += 1 }
            guard index < characters.count, characters[index] == "=", !name.isEmpty else { break }
            index += 1
            while index < characters.count, characters[index].isWhitespace { index += 1 }
            var value = ""
            if index < characters.count, characters[index] == "\"" {
                index += 1
                while index < characters.count, characters[index] != "\"" {
                    if characters[index] == "\\", index + 1 < characters.count { index += 1 }
                    value.append(characters[index])
                    index += 1
                }
                index += 1
            } else {
                while index < characters.count, characters[index] != ",", !characters[index].isWhitespace {
                    value.append(characters[index])
                    index += 1
                }
            }
            let key = name.lowercased()
            if result[key] == nil { result[key] = value }
        }
        return result
    }
}
