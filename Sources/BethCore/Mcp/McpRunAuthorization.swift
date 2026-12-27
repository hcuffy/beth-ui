public struct McpRunAuthorization: Equatable, Sendable {
    public let request: McpRunRequest
    let requiresReadOnlyTool: Bool

    private init(request: McpRunRequest, requiresReadOnlyTool: Bool) {
        self.request = request
        self.requiresReadOnlyTool = requiresReadOnlyTool
    }

    public static func confirmedByUser(_ request: McpRunRequest) -> McpRunAuthorization {
        McpRunAuthorization(request: request, requiresReadOnlyTool: false)
    }

    public static func readOnlyRun(_ request: McpRunRequest) -> McpRunAuthorization {
        McpRunAuthorization(request: request, requiresReadOnlyTool: true)
    }

    public static func approvedSchedule(of widget: McpWidget) -> McpRunAuthorization? {
        guard widget.isScheduledRunApproved else { return nil }
        return readOnlyRun(McpRunRequest(widget: widget))
    }
}

extension McpRunRequest {
    public init(widget: McpWidget) {
        self.init(serverId: widget.serverId, toolName: widget.toolName, arguments: widget.arguments)
    }
}
