import Foundation

public enum McpFieldKind: Equatable, Sendable {
    case text
    case choice([String])
    case number
    case integer
    case boolean
    case textList
    case json
}

public struct McpFormField: Equatable, Sendable, Identifiable {
    public var name: String
    public var title: String
    public var description: String?
    public var isRequired: Bool
    public var kind: McpFieldKind
    public var defaultText: String?

    public var id: String { name }

    public init(
        name: String, title: String? = nil, kind: McpFieldKind, isRequired: Bool = false, description: String? = nil, defaultText: String? = nil
    ) {
        self.name = name
        self.title = title ?? name
        self.kind = kind
        self.isRequired = isRequired
        self.description = description
        self.defaultText = defaultText
    }
}

public enum McpToolForm {
    public static func fields(from inputSchema: JsonValue) -> [McpFormField] {
        guard let properties = inputSchema["properties"]?.objectValue else { return [] }
        let required = (inputSchema["required"]?.arrayValue ?? []).compactMap(\.stringValue)
        var orderedRequired: [String] = []
        for name in required where properties[name] != nil && !orderedRequired.contains(name) { orderedRequired.append(name) }
        let optional = properties.keys.filter { !orderedRequired.contains($0) }.sorted()
        return (orderedRequired + optional).compactMap { name in
            properties[name].map { field(name: name, schema: $0, isRequired: orderedRequired.contains(name)) }
        }
    }

    private static func field(name: String, schema: JsonValue, isRequired: Bool) -> McpFormField {
        let kind = kind(of: schema)
        return McpFormField(
            name: name, title: schema["title"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }, kind: kind, isRequired: isRequired,
            description: schema["description"]?.stringValue, defaultText: schema["default"].flatMap { defaultText($0, kind: kind) })
    }

    private static func kind(of schema: JsonValue) -> McpFieldKind {
        switch typeName(of: schema) {
        case "string":
            let values = schema["enum"]?.arrayValue?.compactMap(\.stringValue)
            if let values, !values.isEmpty, values.count == schema["enum"]?.arrayValue?.count { return .choice(values) }
            return .text
        case "number": return .number
        case "integer": return .integer
        case "boolean": return .boolean
        case "array": return typeName(of: schema["items"] ?? .null) == "string" ? .textList : .json
        default: return .json
        }
    }

    private static func typeName(of schema: JsonValue) -> String? {
        guard let type = schema["type"] else { return nil }
        if let name = type.stringValue { return name }
        let names = (type.arrayValue ?? []).compactMap(\.stringValue).filter { $0 != "null" }
        return names.count == 1 ? names.first : nil
    }

    private static func defaultText(_ value: JsonValue, kind: McpFieldKind) -> String? {
        switch value {
        case .null: return nil
        case .string(let text): return text
        case .bool(let flag): return flag ? "true" : "false"
        case .integer(let number): return String(number)
        case .number(let number): return JsonValue.renderedNumber(number)
        case .array(let items):
            if kind == .textList, items.allSatisfy({ $0.stringValue != nil }) { return items.compactMap(\.stringValue).joined(separator: "\n") }
            return value.renderedText
        case .object: return value.renderedText
        }
    }
}
