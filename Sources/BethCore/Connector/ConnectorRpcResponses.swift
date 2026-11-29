import Foundation

struct ConnectorLoggedCall: Equatable {
    var tool: String
    var outcome: ConnectorCallOutcome
}

struct ConnectorMcpResult {
    var response: ConnectorHttpResponse
    var call: ConnectorLoggedCall?
}

struct ConnectorRpcContext {
    var id: JsonValue = .null
    var status = 200
    var headers: [String: String] = [:]
    var call: ConnectorLoggedCall?
}

struct ConnectorRpcFailure {
    var code: Int
    var message: String
}

enum ConnectorRpcResponses {
    static let parseError = -32700
    static let invalidRequest = -32600
    static let methodNotFound = -32601
    static let invalidParams = -32602
    static let internalError = -32603

    static func encode(_ value: JsonValue) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)) ?? Data()
    }

    static func result(_ result: JsonValue, _ context: ConnectorRpcContext = ConnectorRpcContext()) -> ConnectorMcpResult {
        let body = encode(.object(["jsonrpc": .string("2.0"), "id": context.id, "result": result]))
        return ConnectorMcpResult(response: .json(status: context.status, body: body, headers: context.headers), call: context.call)
    }

    static func error(_ failure: ConnectorRpcFailure, _ context: ConnectorRpcContext = ConnectorRpcContext()) -> ConnectorMcpResult {
        let detail = JsonValue.object(["code": .number(Double(failure.code)), "message": .string(failure.message)])
        let body = encode(.object(["jsonrpc": .string("2.0"), "id": context.id, "error": detail]))
        return ConnectorMcpResult(response: .json(status: context.status, body: body, headers: context.headers), call: context.call)
    }

    static let accepted = ConnectorMcpResult(response: .empty(status: 202), call: nil)

    static func toolResult(_ value: JsonValue) -> JsonValue {
        .object([
            "content": .array([.object(["type": .string("text"), "text": .string(value.renderedText)])]),
            "structuredContent": value,
        ])
    }

    static func toolFailure(_ message: String) -> JsonValue {
        .object(["content": .array([.object(["type": .string("text"), "text": .string(message)])]), "isError": .bool(true)])
    }
}
