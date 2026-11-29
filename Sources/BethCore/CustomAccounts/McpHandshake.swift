import Foundation

struct McpHandshakeResult: Sendable {
    var summary: McpServerSummary
    var tools: [McpToolDescriptor]
    var nextId: Int
}

struct McpHandshake: Sendable {
    static let protocolVersion = "2025-06-18"
    static let listedToolNames = 5

    let clientVersion: String

    func run(over transport: any McpTransport) async throws -> McpServerSummary {
        try await connect(over: transport).summary
    }

    func connect(over transport: any McpTransport) async throws -> McpHandshakeResult {
        let initializeParams = McpInitializeParams(
            protocolVersion: Self.protocolVersion, clientInfo: McpClientInfo(name: "Beth", version: clientVersion))
        let initializeRequest = try JsonRpc.request(id: 1, method: "initialize", params: initializeParams)
        guard let initializeResponse = try await transport.send(initializeRequest, expectingResponseTo: 1) else {
            throw McpTestError.invalidResponse("no answer to initialize")
        }
        let initialized: McpInitializeResult = try JsonRpc.decodeResult(McpInitializeResult.self, from: initializeResponse)
        let initializedNotice = try JsonRpc.notification(method: "notifications/initialized", params: McpEmptyObject())
        _ = try await transport.send(initializedNotice, expectingResponseTo: nil)
        let listing = try await McpToolLister.list(over: transport, firstId: 2)
        let summary = McpServerSummary(
            serverName: initialized.serverInfo?.name ?? "unknown",
            serverVersion: initialized.serverInfo?.version ?? "unknown",
            toolCount: listing.tools.count,
            toolNames: listing.tools.prefix(Self.listedToolNames).map(\.name)
        )
        return McpHandshakeResult(summary: summary, tools: listing.tools, nextId: listing.nextId)
    }
}
