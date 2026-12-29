import Foundation

public enum JsonRpcId: Decodable, Equatable, Sendable {
    case number(Int)
    case text(String)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    var integer: Int? {
        switch self {
        case .number(let number): number
        case .text(let text): Int(text)
        }
    }
}

public struct JsonRpcErrorBody: Decodable, Equatable, Sendable {
    public var code: Int
    public var message: String
}

struct JsonRpcHeader: Decodable {
    var id: JsonRpcId?
    var method: String?
    var error: JsonRpcErrorBody?
}

struct JsonRpcEnvelope<Result: Decodable>: Decodable {
    var result: Result?
}

struct JsonRpcRequestMessage<Params: Encodable>: Encodable {
    var jsonrpc = "2.0"
    var id: Int?
    var method: String
    var params: Params
}

struct McpEmptyObject: Codable, Equatable {}

struct McpClientInfo: Encodable {
    var name: String
    var version: String
}

struct McpInitializeParams: Encodable {
    var protocolVersion: String
    var capabilities = McpEmptyObject()
    var clientInfo: McpClientInfo
}

struct McpInitializeResult: Decodable {
    struct ServerInfo: Decodable {
        var name: String?
        var version: String?
    }

    var serverInfo: ServerInfo?
}

struct McpListParams: Encodable {
    var cursor: String?
}

struct McpToolsListResult: Decodable {
    var tools: [McpToolDescriptor]
    var nextCursor: String?
}

struct McpToolCallParams: Encodable {
    var name: String
    var arguments: [String: JsonValue]
}

struct McpToolCallResult: Decodable {
    struct Resource: Decodable {
        var text: String?
    }

    struct Content: Decodable {
        var type: String?
        var text: String?
        var resource: Resource?
    }

    var content: [Content]?
    var structuredContent: JsonValue?
    var isError: Bool?
}

public enum JsonRpc {
    public static func request<Params: Encodable>(id: Int, method: String, params: Params) throws -> Data {
        try encode(JsonRpcRequestMessage(id: id, method: method, params: params))
    }

    public static func notification<Params: Encodable>(method: String, params: Params) throws -> Data {
        try encode(JsonRpcRequestMessage(id: nil, method: method, params: params))
    }

    private static func encode<Message: Encodable>(_ message: Message) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(message)
    }

    static let pendingPingReplyLimit = 8

    static func pingReply(to message: JsonValue) -> Data? {
        guard message["method"] == .string("ping"), let id = message["id"] else { return nil }
        return try? encode(JsonValue.object(["jsonrpc": .string("2.0"), "id": id, "result": .object([:])]))
    }

    public static func responseId(of data: Data) -> Int? {
        guard let header = try? JSONDecoder().decode(JsonRpcHeader.self, from: data), header.method == nil else { return nil }
        return header.id?.integer
    }

    public static func decodeResult<Result: Decodable>(_ type: Result.Type, from data: Data) throws(McpTestError) -> Result {
        guard let header = try? JSONDecoder().decode(JsonRpcHeader.self, from: data) else {
            throw .invalidResponse("not a JSON-RPC message")
        }
        if let error = header.error {
            throw .rpc(code: error.code, message: error.message)
        }
        guard let result = (try? JSONDecoder().decode(JsonRpcEnvelope<Result>.self, from: data))?.result else {
            throw .invalidResponse("missing or malformed result")
        }
        return result
    }
}
