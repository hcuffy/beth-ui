enum SecretAssignment {
    private static let nameLimit = 128
    private static let valueLimit = 256
    private static let minimumValueCount = 8
    private static let valueEnds: Set<Character> = [" ", "\t", "\"", "'", "`", ",", ";", ")", "]", "}", "&"]
    private static let placeholderStarts: Set<Character> = ["$", "<", "{", "%", "*", "=", ":", "(", "["]

    private static let passwordNames = ["password", "passwd", "passphrase", "pwd", "secret"]
    private static let describingWords = ["password", "passwd", "passphrase", "secret", "token"]
    private static let minimumPassphraseCount = 16

    static func isPresent(in line: Substring) -> Bool {
        let characters = Array(line)
        return characters.indices.contains { index in
            guard characters[index] == "=" || characters[index] == ":" else { return false }
            guard let name = name(before: index, in: characters), SecretDetector.isSecretLikeName(name) else { return false }
            return isLiteral(value(after: index, in: characters), assignedTo: name)
        }
    }

    private static func name(before separator: Int, in characters: [Character]) -> String? {
        var end = separator
        while end > 0, [" ", "\t", "\"", "'"].contains(characters[end - 1]), separator - end < 4 { end -= 1 }
        var start = end
        while start > 0, end - start < nameLimit, isNameCharacter(characters[start - 1]) { start -= 1 }
        return start < end ? String(characters[start..<end]) : nil
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || "_-.".contains(character))
    }

    private static func value(after separator: Int, in characters: [Character]) -> String {
        var start = separator + 1
        while start < characters.count, [" ", "\t", "\"", "'"].contains(characters[start]), start - separator < 4 { start += 1 }
        var end = start
        while end < characters.count, end - start < valueLimit, !valueEnds.contains(characters[end]) { end += 1 }
        return start < end ? String(characters[start..<end]) : ""
    }

    private static func isLiteral(_ value: String, assignedTo name: String) -> Bool {
        guard value.count >= minimumValueCount, let first = value.first, !placeholderStarts.contains(first) else { return false }
        guard !value.contains("("), !value.hasPrefix("//") else { return false }
        if value.contains(where: \.isNumber) || isPassphrase(value, assignedTo: name) { return true }
        return name.contains("_") && name == name.uppercased()
    }

    private static func isPassphrase(_ value: String, assignedTo name: String) -> Bool {
        let lowered = name.lowercased()
        guard passwordNames.contains(where: lowered.hasSuffix), value.count >= minimumPassphraseCount else { return false }
        guard !describingWords.contains(where: value.contains) else { return false }
        return value.allSatisfy { $0.isLetter && $0.isLowercase }
    }
}
