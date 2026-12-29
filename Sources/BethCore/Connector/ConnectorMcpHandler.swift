import Foundation

final class ConnectorMcpHandler: Sendable {
    static let latestProtocolVersion = "2025-06-18"
    static let supportedProtocolVersions: Set<String> = ["2025-06-18", "2025-03-26", "2024-11-05"]
    static let serverVersion = "1.0"
    static let sessionHeader = "Mcp-Session-Id"

    private let sessions = ConnectorSessions()
    private let tools: any ConnectorToolRunning
    private let badRequest = ConnectorRpcContext(status: 400)

    init(tools: any ConnectorToolRunning) {
        self.tools = tools
    }

    func handle(body: Data, sessionId: String?, config: ConnectorRuntimeConfig) async -> ConnectorMcpResult {
        guard let message = try? JSONDecoder().decode(JsonValue.self, from: body) else {
            return ConnectorRpcResponses.error(ConnectorRpcFailure(code: ConnectorRpcResponses.parseError, message: "Parse error"), badRequest)
        }
        if case .array = message {
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.invalidRequest, message: "Batch requests are not supported"), badRequest)
        }
        guard let object = message.objectValue, object["jsonrpc"]?.stringValue == "2.0", let method = object["method"]?.stringValue else {
            return isClientResponse(message) ? ConnectorRpcResponses.accepted : invalidRequest()
        }
        let id = object["id"]
        if let id, !isValidId(id) { return invalidRequest() }
        if method == "initialize" { return initialize(id: id, params: object["params"]) }
        if let failure = sessionFailure(sessionId) { return failure }
        guard let id else { return ConnectorRpcResponses.accepted }
        switch method {
        case "ping": return ConnectorRpcResponses.result(.object([:]), ConnectorRpcContext(id: id))
        case "tools/list": return ConnectorRpcResponses.result(listTools(config), ConnectorRpcContext(id: id))
        case "tools/call":
            return await callTool(
                CallRequest(id: id, params: object["params"], clientName: sessionId.flatMap(sessions.clientName(for:))), config: config)
        default:
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.methodNotFound, message: "Method not found"), ConnectorRpcContext(id: id))
        }
    }

    private func invalidRequest() -> ConnectorMcpResult {
        ConnectorRpcResponses.error(ConnectorRpcFailure(code: ConnectorRpcResponses.invalidRequest, message: "Invalid request"), badRequest)
    }

    private func isClientResponse(_ message: JsonValue) -> Bool {
        guard let object = message.objectValue, object["method"] == nil, object["id"] != nil else { return false }
        return object["result"] != nil || object["error"] != nil
    }

    private func isValidId(_ id: JsonValue) -> Bool {
        switch id {
        case .integer, .number, .string: true
        default: false
        }
    }

    private func sessionFailure(_ sessionId: String?) -> ConnectorMcpResult? {
        guard let sessionId, !sessionId.isEmpty else {
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.invalidRequest, message: "Missing Mcp-Session-Id"), badRequest)
        }
        guard sessions.contains(sessionId) else {
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.invalidRequest, message: "Unknown session"), ConnectorRpcContext(status: 404))
        }
        return nil
    }

    private func initialize(id: JsonValue?, params: JsonValue?) -> ConnectorMcpResult {
        guard let id else { return invalidRequest() }
        let requested = params?["protocolVersion"]?.stringValue ?? ""
        let version = Self.supportedProtocolVersions.contains(requested) ? requested : Self.latestProtocolVersion
        guard let session = try? sessions.issue(clientName: params?["clientInfo"]?["name"]?.stringValue) else {
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.internalError, message: "Internal error"), ConnectorRpcContext(id: id, status: 500))
        }
        let result = JsonValue.object([
            "protocolVersion": .string(version),
            "capabilities": .object(["tools": .object([:])]),
            "serverInfo": .object(["name": .string("Beth"), "version": .string(Self.serverVersion)]),
        ])
        return ConnectorRpcResponses.result(result, ConnectorRpcContext(id: id, headers: [Self.sessionHeader: session]))
    }

    private func listTools(_ config: ConnectorRuntimeConfig) -> JsonValue {
        .object(["tools": .array(ConnectorTools.all.filter { config.enabledTools.contains($0.name) }.map(\.descriptor))])
    }

    private struct CallRequest {
        let id: JsonValue
        let params: JsonValue?
        let clientName: String?
    }

    private func callTool(_ request: CallRequest, config: ConnectorRuntimeConfig) async -> ConnectorMcpResult {
        let id = request.id
        let params = request.params
        let clientName = request.clientName
        guard let name = params?["name"]?.stringValue, ConnectorTools.tool(named: name) != nil, config.enabledTools.contains(name) else {
            return ConnectorRpcResponses.error(
                ConnectorRpcFailure(code: ConnectorRpcResponses.invalidParams, message: "Unknown or disabled tool"),
                ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: "-", outcome: .error)))
        }
        do {
            let value = try await tools.run(
                ConnectorToolCall(name: name, arguments: params?["arguments"], detail: config.todayDetail, clientName: clientName))
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolResult(value), ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .allowed)))
        } catch .rejectedByUser {
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolFailure("The user rejected this action."),
                ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .rejectedByUser)))
        } catch .approvalTimedOut {
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolFailure(
                    "The user did not answer within \(ConnectorLimits.approvalTimeoutSeconds) seconds, so nothing was done."),
                ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .timedOut)))
        } catch .approvalNotShown {
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolFailure("Beth could not show the approval request, so nothing was done."),
                ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .notShown)))
        } catch .invalidArguments(let message) {
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolFailure(message), ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .error)))
        } catch {
            return ConnectorRpcResponses.result(
                ConnectorRpcResponses.toolFailure("The tool failed."),
                ConnectorRpcContext(id: id, call: ConnectorLoggedCall(tool: name, outcome: .error)))
        }
    }
}
