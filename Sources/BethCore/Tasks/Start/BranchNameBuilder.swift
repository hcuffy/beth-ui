import Foundation

public enum BranchNameBuilder {
    public static let slugLimit = 50
    private static let fallbackName = "feature/work-item"

    public static func branchName(for item: WorkItem) -> String {
        let type = isFix(item) ? "fix" : "feature"
        let identifier = identifierPart(item.identifier)
        let slug = slug(from: item.title)
        let parts = [identifier, slug].filter { !$0.isEmpty }
        let name = "\(type)/" + (parts.isEmpty ? "work-item" : parts.joined(separator: "-"))
        return GitRefValidator.isValidBranchName(name) ? name : fallbackName
    }

    public static func slug(from text: String) -> String {
        let collapsed = collapse(text)
        guard collapsed.count > slugLimit else { return collapsed }
        let characters = Array(collapsed)
        let head = String(characters[0..<slugLimit])
        guard characters[slugLimit] != "-" else { return trim(head) }
        guard let lastDash = head.lastIndex(of: "-") else { return trim(head) }
        return trim(String(head[head.startIndex..<lastDash]))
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
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        var result = ""
        var pendingDash = false
        for scalar in folded.unicodeScalars {
            let isAlphanumeric = scalar.isASCII && (("a"..."z").contains(Character(scalar)) || ("0"..."9").contains(Character(scalar)))
            if isAlphanumeric {
                if pendingDash && !result.isEmpty { result.append("-") }
                pendingDash = false
                result.unicodeScalars.append(scalar)
            } else {
                pendingDash = true
            }
        }
        return result
    }

    private static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
