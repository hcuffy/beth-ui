import Foundation

public enum GitRefValidator {
    private static let forbiddenCharacters = Set(" ~^:?*[\\\u{7F}")

    public static func isValidBranchName(_ name: String) -> Bool {
        guard !name.isEmpty, name != "@", !name.hasPrefix("-"), !name.hasPrefix("/"), !name.hasSuffix("/"), !name.hasSuffix("."),
            !name.hasSuffix(".lock"), !name.contains(".."), !name.contains("@{"), !name.contains("//")
        else { return false }
        guard name.unicodeScalars.allSatisfy({ $0.value >= 0x20 && !forbiddenCharacters.contains(Character($0)) }) else { return false }
        return name.split(separator: "/").allSatisfy { !$0.hasPrefix(".") && !$0.hasSuffix(".lock") }
    }

    public static func isValidCommitHash(_ value: String) -> Bool {
        (4...64).contains(value.count) && value.allSatisfy { $0.isHexDigit && $0.isASCII }
    }

    public static func isValidResetTarget(_ value: String) -> Bool {
        if isValidCommitHash(value) {
            return true
        }
        guard value.hasPrefix("HEAD") else { return false }
        let rest = value.dropFirst(4)
        return rest.isEmpty || (rest.hasPrefix("~") && rest.count > 1 && rest.dropFirst().allSatisfy { $0.isASCII && $0.isNumber })
    }
}
