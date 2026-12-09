import Foundation

public enum BranchNameBuilder {
    public static let slugLimit = 50
    public static let slugByteLimit = 100
    private static let fallbackName = "feature/work-item"
    private static let latinFolds: [Character: String] = ["ß": "ss", "æ": "ae", "œ": "oe", "ø": "o", "ł": "l", "đ": "d"]
    private static let wordCategories: Set<Unicode.GeneralCategory> = [
        .lowercaseLetter, .uppercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber, .nonspacingMark, .spacingMark,
    ]

    public static func branchName(for item: WorkItem, template: String = BranchNameTemplate.defaultValue) -> String {
        let values = BranchNameValues(type: isFix(item) ? "fix" : "feature", id: identifierPart(item.identifier), slug: slug(from: item.title))
        let rendered =
            BranchNameTemplate.render(template, values: values) ?? BranchNameTemplate.render(BranchNameTemplate.defaultValue, values: values)
        guard let name = rendered, GitRefValidator.isValidBranchName(name) else { return fallbackName }
        return name
    }

    public static func slug(from text: String) -> String {
        let collapsed = Array(collapse(text))
        let limit = allowedLength(of: collapsed)
        guard collapsed.count > limit else { return String(collapsed) }
        let head = String(collapsed[0..<limit])
        guard collapsed[limit] != "-" else { return trim(head) }
        guard let lastDash = head.lastIndex(of: "-") else { return trim(head) }
        return trim(String(head[head.startIndex..<lastDash]))
    }

    private static func allowedLength(of characters: [Character]) -> Int {
        var bytes = 0
        var length = 0
        for character in characters.prefix(slugLimit) {
            bytes += String(character).utf8.count
            guard bytes <= slugByteLimit else { break }
            length += 1
        }
        return length
    }

    private static func isFix(_ item: WorkItem) -> Bool {
        item.labels.contains { label in
            let lowered = label.lowercased()
            return lowered.contains("bug") || lowered.contains("fix")
        }
    }

    private static func identifierPart(_ identifier: String) -> String {
        let stripped = identifier.filter { $0 != "#" && $0 != "!" }
        return collapse(stripped)
    }

    private static func collapse(_ text: String) -> String {
        var result = ""
        var pendingDash = false
        for scalar in fold(text).unicodeScalars {
            if wordCategories.contains(scalar.properties.generalCategory) {
                if pendingDash && !result.isEmpty { result.append("-") }
                pendingDash = false
                result.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
        }
        return result
    }

    private static func fold(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().map(foldCharacter).joined()
    }

    private static func foldCharacter(_ character: Character) -> String {
        guard !character.isASCII, let first = character.unicodeScalars.first, isLatin(first) else { return String(character) }
        if let replacement = latinFolds[character] { return replacement }
        return String(character).folding(options: .diacriticInsensitive, locale: nil)
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        (0x41...0x24F).contains(scalar.value) || (0x1E00...0x1EFF).contains(scalar.value)
    }

    private static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
