import Foundation

public enum McpArgumentError: Error, Equatable, Sendable {
    case missing(field: String)
    case invalidNumber(field: String)
    case invalidInteger(field: String)
    case invalidBoolean(field: String)
    case invalidJson(field: String)

    public var message: String {
        switch self {
        case .missing(let field): "\(field) is required."
        case .invalidNumber(let field): "\(field) must be a number."
        case .invalidInteger(let field): "\(field) must be a whole number."
        case .invalidBoolean(let field): "\(field) must be true or false."
        case .invalidJson(let field): "\(field) is not valid JSON."
        }
    }
}

public enum McpArgumentBuilder {
    public static func arguments(_ fields: [McpFormField], values: [String: String]) throws(McpArgumentError) -> [String: JsonValue] {
        var result: [String: JsonValue] = [:]
        for field in fields {
            let raw = values[field.name] ?? ""
            let isEmpty = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if isEmpty {
                if field.isRequired { throw .missing(field: field.name) }
                continue
            }
            result[field.name] = try value(for: field, raw: raw)
        }
        return result
    }

    public static func secretLikeFields(_ fields: [McpFormField], values: [String: String]) -> [String] {
        fields.filter { field in
            guard let value = values[field.name], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            return SecretDetector.isSecretLikeName(field.name)
                || value.split(separator: "\n").contains { SecretDetector.isSecretLikeValue(String($0)) }
                || SecretDetector.isSecretLikeValue(value)
        }.map(\.name)
    }

    private static func value(for field: McpFormField, raw: String) throws(McpArgumentError) -> JsonValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch field.kind {
        case .text, .choice:
            return .string(raw)
        case .number:
            guard let number = Double(trimmed), number.isFinite else { throw .invalidNumber(field: field.name) }
            return .number(number)
        case .integer:
            guard let number = Double(trimmed), number.isFinite, number.truncatingRemainder(dividingBy: 1) == 0 else {
                throw .invalidInteger(field: field.name)
            }
            return .number(number)
        case .boolean:
            switch trimmed {
            case "true": return .bool(true)
            case "false": return .bool(false)
            default: throw .invalidBoolean(field: field.name)
            }
        case .textList:
            let lines = raw.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            return .array(lines.map { JsonValue.string($0) })
        case .json:
            guard let parsed = try? JSONDecoder().decode(JsonValue.self, from: Data(trimmed.utf8)) else { throw .invalidJson(field: field.name) }
            return parsed
        }
    }
}
