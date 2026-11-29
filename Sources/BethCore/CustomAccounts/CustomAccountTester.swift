import Foundation

public struct CustomAccountTester: Sendable {
    private let secretStore: any SecretStore
    private let service: CustomServiceTester
    private let mcp: McpConnectionTester
    private let tokenSources: McpTokenSourceFactory?

    public init(
        secretStore: any SecretStore, service: CustomServiceTester = CustomServiceTester(), mcp: McpConnectionTester,
        tokenSources: McpTokenSourceFactory? = nil
    ) {
        self.secretStore = secretStore
        self.service = service
        self.mcp = mcp
        self.tokenSources = tokenSources
    }

    public func run(_ submission: CustomAccountSubmission) async -> CustomTestResult {
        switch submission.account.kind {
        case .service(let config):
            guard let token = secret(config.tokenReference, pending: submission.secrets) else {
                return CustomTestResult(isSuccess: false, summary: "No token is saved for this service.")
            }
            guard let request = CustomServiceRequestBuilder.build(config: config, token: token) else {
                return CustomTestResult(isSuccess: false, summary: "The base URL is not valid.")
            }
            return await service.test(request)
        case .mcp(let config):
            return await runMcp(config, accountId: submission.account.id, pending: submission.secrets)
        }
    }

    public func mcpRequest(for config: CustomMcpConfig, accountId: UUID? = nil, pending: [String: String]) -> McpTestRequest? {
        switch config.transport {
        case .stdio(let command, let arguments, let environment):
            guard let values = resolve(environment, pending: pending), let resolved = resolve(arguments, pending: pending) else { return nil }
            return .stdio(McpLaunchSpec(command: command, arguments: resolved, environment: values))
        case .http(let url, let headers):
            guard let parsed = CustomAccountValidator.parsedUrl(url), let values = resolve(headers, pending: pending) else { return nil }
            let spec = McpHttpSpec(url: parsed, headers: values)
            guard let accountId, let tokenSources else { return .http(spec) }
            return tokenSources.attaching(to: .http(spec), accountId: accountId)
        }
    }

    private func runMcp(_ config: CustomMcpConfig, accountId: UUID, pending: [String: String]) async -> CustomTestResult {
        guard let request = mcpRequest(for: config, accountId: accountId, pending: pending) else {
            return CustomTestResult(isSuccess: false, summary: "A secret value is missing or the URL is not valid.")
        }
        switch await mcp.test(request) {
        case .success(let summary):
            let names = summary.toolNames.joined(separator: ", ")
            let more = summary.toolCount > summary.toolNames.count ? ", ..." : ""
            return CustomTestResult(
                isSuccess: true,
                summary: "\(summary.serverName) \(summary.serverVersion), \(summary.toolCount) tools",
                detail: summary.toolCount == 0 ? nil : names + more
            )
        case .failure(let message, let tail):
            return CustomTestResult(isSuccess: false, summary: message, detail: tail)
        }
    }

    private func resolve(_ entries: [CustomEntry], pending: [String: String]) -> [String: String]? {
        var values: [String: String] = [:]
        for entry in entries {
            switch entry.value {
            case .plain(let value):
                values[entry.name] = value
            case .secret(let reference):
                guard let value = secret(reference, pending: pending) else { return nil }
                values[entry.name] = value
            }
        }
        return values
    }

    private func resolve(_ arguments: [CustomArgument], pending: [String: String]) -> [String]? {
        var values: [String] = []
        for argument in arguments {
            switch argument {
            case .plain(let value):
                values.append(value)
            case .secret(let reference):
                guard let value = secret(reference, pending: pending) else { return nil }
                values.append(value)
            }
        }
        return values
    }

    private func secret(_ reference: String, pending: [String: String]) -> String? {
        if let value = pending[reference], !value.isEmpty { return value }
        guard let stored = try? secretStore.readSecret(account: reference), !stored.isEmpty else { return nil }
        return stored
    }
}
