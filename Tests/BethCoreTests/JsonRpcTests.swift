import Foundation
import Testing

@testable import BethCore

struct JsonRpcTests {
    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func initializeRequestHasTheRequiredShape() throws {
        let params = McpInitializeParams(protocolVersion: "2025-06-18", clientInfo: McpClientInfo(name: "Beth", version: "1.2"))
        let data = try JsonRpc.request(id: 1, method: "initialize", params: params)
        let json = try object(data)
        #expect(json["jsonrpc"] as? String == "2.0")
        #expect(json["id"] as? Int == 1)
        #expect(json["method"] as? String == "initialize")
        let body = try #require(json["params"] as? [String: Any])
        #expect(body["protocolVersion"] as? String == "2025-06-18")
        #expect((body["capabilities"] as? [String: Any])?.isEmpty == true)
        let info = try #require(body["clientInfo"] as? [String: String])
        #expect(info == ["name": "Beth", "version": "1.2"])
        #expect(!data.contains(0x0A))
    }

    @Test func notificationHasNoId() throws {
        let data = try JsonRpc.notification(method: "notifications/initialized", params: McpEmptyObject())
        let json = try object(data)
        #expect(json["id"] == nil)
        #expect(json["method"] as? String == "notifications/initialized")
    }

    @Test func responseIdIgnoresNotificationsAndServerRequests() {
        #expect(JsonRpc.responseId(of: Data(#"{"jsonrpc":"2.0","id":2,"result":{}}"#.utf8)) == 2)
        #expect(JsonRpc.responseId(of: Data(#"{"jsonrpc":"2.0","id":"7","result":{}}"#.utf8)) == 7)
        #expect(JsonRpc.responseId(of: Data(#"{"jsonrpc":"2.0","method":"notifications/message","params":{}}"#.utf8)) == nil)
        #expect(JsonRpc.responseId(of: Data(#"{"jsonrpc":"2.0","id":3,"method":"ping"}"#.utf8)) == nil)
        #expect(JsonRpc.responseId(of: Data("log line".utf8)) == nil)
    }

    @Test func decodesInitializeResult() throws {
        let data = Data(#"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18","serverInfo":{"name":"demo","version":"3.1"}}}"#.utf8)
        let result = try JsonRpc.decodeResult(McpInitializeResult.self, from: data)
        #expect(result.serverInfo?.name == "demo")
        #expect(result.serverInfo?.version == "3.1")
    }

    @Test func serverErrorBecomesRpcError() {
        let data = Data(#"{"jsonrpc":"2.0","id":1,"error":{"code":-32601,"message":"Method not found"}}"#.utf8)
        #expect(throws: McpTestError.rpc(code: -32601, message: "Method not found")) {
            try JsonRpc.decodeResult(McpToolsListResult.self, from: data)
        }
    }

    @Test func malformedResultIsReported() {
        let data = Data(#"{"jsonrpc":"2.0","id":2,"result":{"tools":"nope"}}"#.utf8)
        #expect(throws: McpTestError.invalidResponse("missing or malformed result")) {
            try JsonRpc.decodeResult(McpToolsListResult.self, from: data)
        }
    }
}
