import Foundation
import Synchronization

@testable import BethCore

final class FakeConnectorTools: ConnectorToolRunning {
    private let calls = Mutex<[String]>([])
    private let storedFailure = Mutex<ConnectorToolError?>(nil)

    var failure: ConnectorToolError? {
        get { storedFailure.withLock { $0 } }
        set { storedFailure.withLock { $0 = newValue } }
    }

    var recordedCalls: [String] { calls.withLock { $0 } }

    func run(_ call: ConnectorToolCall) async throws(ConnectorToolError) -> JsonValue {
        calls.withLock { $0.append(call.name) }
        if let failure { throw failure }
        return .object(["tool": .string(call.name), "detail": .string(call.detail.rawValue)])
    }
}

final class LogRecorder: Sendable {
    private let entries = Mutex<[String]>([])

    var recorded: [String] { entries.withLock { $0 } }

    var sink: ConnectorLogSink {
        { tool, outcome in self.entries.withLock { $0.append("\(tool):\(outcome.rawValue)") } }
    }
}

enum ConnectorFixtures {
    static let token = "test-token-value"
    static let bothTools: Set<String> = ["list_today", "get_agent_status"]
    static let allTools: Set<String> = bothTools.union(["add_task"])

    static func config(tools: Set<String> = bothTools, origins: Set<String> = []) -> ConnectorRuntimeConfig {
        ConnectorRuntimeConfig(enabledTools: tools, todayDetail: .countsOnly, allowedOrigins: origins)
    }

    static func body(_ method: String, id: Int? = 1, params: [String: JsonValue]? = nil) -> Data {
        var object: [String: JsonValue] = ["jsonrpc": .string("2.0"), "method": .string(method)]
        if let id { object["id"] = .number(Double(id)) }
        if let params { object["params"] = .object(params) }
        return ConnectorRpcResponses.encode(.object(object))
    }

    static func json(_ response: ConnectorHttpResponse) -> JsonValue? {
        try? JSONDecoder().decode(JsonValue.self, from: response.body)
    }
}
