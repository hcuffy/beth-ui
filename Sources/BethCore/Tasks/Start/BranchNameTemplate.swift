import Foundation

public enum BranchNameTemplateError: Error, Sendable, Equatable {
    case unknownPlaceholder(String)
    case unbalancedBrace
    case missingIdentifierOrSlug
    case invalidBranchName(String)

    public var message: String {
        switch self {
        case .unknownPlaceholder(let name): "Unknown placeholder {\(name)}. Use {type}, {id} and {slug}."
        case .unbalancedBrace: "A { or } is not part of a placeholder. Use {type}, {id} and {slug}."
        case .missingIdentifierOrSlug: "Use {id} or {slug} so every task gets its own branch."
        case .invalidBranchName(let example): "This gives \"\(example)\", which git does not accept as a branch name."
        }
    }
}

public struct BranchNameValues: Sendable, Equatable {
    public var type: String
    public var id: String
    public var slug: String

    public init(type: String, id: String, slug: String) {
        self.type = type
        self.id = id
        self.slug = slug
    }
}

public enum BranchNameTemplate {
    public static let defaultValue = "{type}/{id}-{slug}"
    public static let placeholders = ["type", "id", "slug"]
    private static let sample = BranchNameValues(type: "feature", id: "abc-123", slug: "add-export")

    public static func validate(_ template: String) throws(BranchNameTemplateError) {
        let pieces = try parse(template)
        let used = Set(pieces.compactMap(\.placeholder))
        guard used.contains("id") || used.contains("slug") else { throw .missingIdentifierOrSlug }
        let raw = join(pieces, values: sample)
        guard GitRefValidator.isValidBranchName(raw) else { throw .invalidBranchName(raw) }
    }

    public static func example(for template: String) -> String? {
        guard (try? validate(template)) != nil, let pieces = try? parse(template) else { return nil }
        return render(pieces, values: sample)
    }

    public static func render(_ template: String, values: BranchNameValues) -> String? {
        guard (try? validate(template)) != nil, let pieces = try? parse(template) else { return nil }
        return render(pieces, values: values)
    }

    private enum Piece {
        case literal(String)
        case placeholder(String)

        var placeholder: String? {
            if case .placeholder(let name) = self { return name }
            return nil
        }
    }

    private static func parse(_ template: String) throws(BranchNameTemplateError) -> [Piece] {
        var pieces: [Piece] = []
        var literal = ""
        var name: String?
        for character in template {
            switch (character, name) {
            case ("{", nil):
                if !literal.isEmpty { pieces.append(.literal(literal)) }
                literal = ""
                name = ""
            case ("{", .some): throw .unbalancedBrace
            case ("}", .some(let found)):
                guard placeholders.contains(found) else { throw .unknownPlaceholder(found) }
                pieces.append(.placeholder(found))
                name = nil
            case ("}", nil): throw .unbalancedBrace
            case (_, .some(let found)): name = found + String(character)
            default: literal.append(character)
            }
        }
        guard name == nil else { throw .unbalancedBrace }
        if !literal.isEmpty { pieces.append(.literal(literal)) }
        return pieces
    }

    private static func render(_ pieces: [Piece], values: BranchNameValues) -> String {
        tidy(join(pieces, values: values))
    }

    private static func join(_ pieces: [Piece], values: BranchNameValues) -> String {
        let hasContent = !values.id.isEmpty || !values.slug.isEmpty
        return pieces.map { piece -> String in
            switch piece {
            case .literal(let text): return text
            case .placeholder("type"): return values.type
            case .placeholder("id"): return values.id
            default: return hasContent ? values.slug : "work-item"
            }
        }.joined()
    }

    private static func tidy(_ text: String) -> String {
        let edges = CharacterSet(charactersIn: "-_.")
        let components = text.split(separator: "/").map { component -> String in
            var collapsed = ""
            for character in component where !(character == "-" && collapsed.hasSuffix("-")) { collapsed.append(character) }
            return collapsed.trimmingCharacters(in: edges)
        }
        return components.filter { !$0.isEmpty }.joined(separator: "/")
    }
}
