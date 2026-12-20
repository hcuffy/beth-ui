import Foundation
import Network

enum PIIAddressDetector {
    private static let versionWords: Set<String> = [
        "version", "ver", "release", "build", "swift", "python", "ruby", "java", "ios", "macos", "xcode", "rev", "revision",
    ]
    private static let versionLeadCharacters = CharacterSet(charactersIn: " @=<>~^:")

    static func matches(in text: String) -> [PIIMatch] {
        ipv4Matches(in: text) + ipv6Matches(in: text)
    }

    private static func ipv4Matches(in text: String) -> [PIIMatch] {
        text.matches(of: /(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)/).compactMap { match in
            let value = String(text[match.range])
            guard PIIBoundary.isIsolatedNumber(match.range, in: text), !isReserved(value), !followsVersionWord(match.range, in: text) else {
                return nil
            }
            return PIIMatch(range: match.range, kind: .ipAddress, canonicalValue: value)
        }
    }

    private static func ipv6Matches(in text: String) -> [PIIMatch] {
        text.matches(of: /[0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,7}/).compactMap { match in
            let value = String(text[match.range])
            guard isPlausibleIPv6Address(value), !touchesAddressCharacter(match.range, in: text) else { return nil }
            return PIIMatch(range: match.range, kind: .ipAddress, canonicalValue: value.lowercased())
        }
    }

    private static func isPlausibleIPv6Address(_ value: String) -> Bool {
        guard value.contains(where: \.isNumber), IPv6Address(value) != nil else { return false }
        let hasUpper = value.contains(where: \.isUppercase)
        let hasLower = value.contains(where: \.isLowercase)
        guard !(hasUpper && hasLower) else { return false }
        return value != "::" && value != "::1"
    }

    private static func touchesAddressCharacter(_ range: Range<String.Index>, in text: String) -> Bool {
        let neighbors = [PIIBoundary.character(before: range.lowerBound, in: text), PIIBoundary.character(at: range.upperBound, in: text)]
        return neighbors.contains { neighbor in
            guard let neighbor else { return false }
            return neighbor == ":" || neighbor == "_" || neighbor.isLetter || neighbor.isNumber
        }
    }

    private static func isReserved(_ value: String) -> Bool {
        value.hasPrefix("127.") || value.hasPrefix("0.") || value == "255.255.255.255"
    }

    private static func followsVersionWord(_ range: Range<String.Index>, in text: String) -> Bool {
        let leading = text[..<range.lowerBound]
        guard let wordEnd = leading.lastIndex(where: { !$0.unicodeScalars.allSatisfy(versionLeadCharacters.contains) }) else { return false }
        let word = String(leading[...wordEnd].reversed().prefix { $0.isLetter }.reversed()).lowercased()
        if word == "v" { return leading.index(after: wordEnd) == range.lowerBound }
        return versionWords.contains(word)
    }
}
