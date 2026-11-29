import Foundation

public enum ConnectorAuth {
    public static func constantTimeEquals(_ first: String, _ second: String) -> Bool {
        let left = Array(first.utf8)
        let right = Array(second.utf8)
        var difference = left.count ^ right.count
        for index in 0..<max(left.count, right.count) {
            let leftByte = index < left.count ? left[index] : 0
            let rightByte = index < right.count ? right[index] : 0
            difference |= Int(leftByte ^ rightByte)
        }
        return difference == 0
    }

    public static func bearerToken(from header: String?) -> String? {
        guard let header, header.count > 7, header.prefix(7).lowercased() == "bearer " else { return nil }
        let token = header.dropFirst(7).trimmingCharacters(in: .whitespaces)
        return token.isEmpty ? nil : token
    }

    public static func isAuthorized(header: String?, expectedToken: String?) -> Bool {
        let provided = bearerToken(from: header) ?? ""
        let expected = expectedToken ?? ""
        let matches = constantTimeEquals(provided, expected)
        return matches && !expected.isEmpty
    }
}

public enum ConnectorOriginPolicy {
    public static func isAllowed(_ origin: String?, allowedOrigins: Set<String>) -> Bool {
        guard let origin else { return true }
        return allowedOrigins.contains(normalized(origin))
    }

    public static func normalized(_ origin: String) -> String {
        var text = origin.trimmingCharacters(in: .whitespaces).lowercased()
        while text.hasSuffix("/") { text.removeLast() }
        return text
    }
}
