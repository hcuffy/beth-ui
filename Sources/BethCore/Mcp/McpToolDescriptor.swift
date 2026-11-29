import Foundation

public struct McpToolAnnotations: Decodable, Equatable, Hashable, Sendable {
    public var title: String?
    public var readOnlyHint: Bool?
    public var destructiveHint: Bool?
    public var idempotentHint: Bool?
    public var openWorldHint: Bool?

    private enum CodingKeys: String, CodingKey {
        case title, readOnlyHint, destructiveHint, idempotentHint, openWorldHint
    }

    public init(
        title: String? = nil, readOnlyHint: Bool? = nil, destructiveHint: Bool? = nil, idempotentHint: Bool? = nil, openWorldHint: Bool? = nil
    ) {
        self.title = title
        self.readOnlyHint = readOnlyHint
        self.destructiveHint = destructiveHint
        self.idempotentHint = idempotentHint
        self.openWorldHint = openWorldHint
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try? container.decodeIfPresent(String.self, forKey: .title)
        readOnlyHint = try? container.decodeIfPresent(Bool.self, forKey: .readOnlyHint)
        destructiveHint = try? container.decodeIfPresent(Bool.self, forKey: .destructiveHint)
        idempotentHint = try? container.decodeIfPresent(Bool.self, forKey: .idempotentHint)
        openWorldHint = try? container.decodeIfPresent(Bool.self, forKey: .openWorldHint)
    }
}

public struct McpToolDescriptor: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public var name: String
    public var title: String?
    public var description: String?
    public var inputSchema: JsonValue
    public var annotations: McpToolAnnotations?

    public var id: String { name }

    private enum CodingKeys: String, CodingKey {
        case name, title, description, inputSchema, annotations
    }

    public init(
        name: String, title: String? = nil, description: String? = nil, inputSchema: JsonValue = .object([:]),
        annotations: McpToolAnnotations? = nil
    ) {
        self.name = name
        self.title = title
        self.description = description
        self.inputSchema = inputSchema
        self.annotations = annotations
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        title = try? container.decodeIfPresent(String.self, forKey: .title)
        description = try? container.decodeIfPresent(String.self, forKey: .description)
        inputSchema = (try? container.decodeIfPresent(JsonValue.self, forKey: .inputSchema)) ?? .object([:])
        annotations = try? container.decodeIfPresent(McpToolAnnotations.self, forKey: .annotations)
    }
}

public struct McpToolResult: Equatable, Sendable {
    public var text: String
    public var structured: JsonValue?
    public var isError: Bool

    public init(text: String, structured: JsonValue? = nil, isError: Bool = false) {
        self.text = text
        self.structured = structured
        self.isError = isError
    }

    init(decoded: McpToolCallResult) {
        let lines = (decoded.content ?? []).compactMap { content -> String? in
            switch content.type ?? "text" {
            case "text": content.text
            case "image", "audio": "[\(content.type ?? "item") omitted]"
            case "resource": content.resource?.text ?? "[resource omitted]"
            case let other: "[\(other) omitted]"
            }
        }
        self.init(text: lines.joined(separator: "\n"), structured: decoded.structuredContent, isError: decoded.isError == true)
    }
}
