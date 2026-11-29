import Foundation
import Observation

public struct McpLoginDependencies: Sendable {
    public var flow: McpOAuthFlow
    public var provider: McpOAuthTokenProvider
    public var records: McpOAuthRecordStore

    public init(flow: McpOAuthFlow, provider: McpOAuthTokenProvider, records: McpOAuthRecordStore) {
        self.flow = flow
        self.provider = provider
        self.records = records
    }
}

@MainActor
@Observable
public final class McpLoginCoordinator {
    public static let unavailableMessage = "Log in in the MCP section."

    public private(set) var runningAccountIds: Set<UUID> = []
    public private(set) var authorizationHosts: [UUID: String] = [:]
    public private(set) var failedLoginAccountIds: Set<UUID> = []
    private var revision = 0

    @ObservationIgnored private weak var servers: McpServersStore?
    @ObservationIgnored private let dependencies: McpLoginDependencies
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

    public init(servers: McpServersStore, dependencies: McpLoginDependencies) {
        self.servers = servers
        self.dependencies = dependencies
    }

    public func isRunning(accountId: UUID) -> Bool {
        runningAccountIds.contains(accountId)
    }

    public func canRetryLogin(accountId: UUID) -> Bool {
        failedLoginAccountIds.contains(accountId)
    }

    public func isLoggedIn(accountId: UUID) -> Bool {
        _ = revision
        return dependencies.records.hasRecord(for: accountId)
    }

    public func supportsLogin(_ account: CustomAccount) -> Bool {
        httpTarget(of: account) != nil
    }

    public func loginHost(for account: CustomAccount) -> String {
        if let known = authorizationHosts[account.id], !known.isEmpty { return known }
        return httpTarget(of: account)?.host(percentEncoded: false) ?? ""
    }

    public func cancel(accountId: UUID) {
        tasks[accountId]?.cancel()
    }

    public func login(accountId: UUID) async {
        guard tasks[accountId] == nil, let servers,
            let account = servers.enabledServers.first(where: { $0.id == accountId }), let url = httpTarget(of: account)
        else { return }
        var challenge: McpAuthChallenge?
        if case .needsLogin(let known) = servers.state(for: accountId) { challenge = known }
        let request = McpOAuthLoginRequest(
            accountId: accountId, serverUrl: url, challenge: challenge,
            isStillWanted: { [weak self] in await self?.isWanted(accountId) ?? false })
        let task = Task { await self.perform(request) }
        tasks[accountId] = task
        runningAccountIds.insert(accountId)
        failedLoginAccountIds.remove(accountId)
        await task.value
        tasks[accountId] = nil
        runningAccountIds.remove(accountId)
        revision += 1
    }

    public func logOut(accountId: UUID) async {
        cancel(accountId: accountId)
        do {
            try await dependencies.provider.logOut(accountId: accountId)
        } catch {
            servers?.markFailed(id: accountId, message: error.message)
            return
        }
        revision += 1
        authorizationHosts[accountId] = nil
        failedLoginAccountIds.remove(accountId)
        await servers?.reconnect(id: accountId)
    }

    private func perform(_ request: McpOAuthLoginRequest) async {
        let flow = dependencies.flow
        do {
            let info = try await flow.discover(request)
            authorizationHosts[request.accountId] = info.authorizationHost
            try await flow.login(request, using: info)
        } catch {
            guard error != .cancelled, !Task.isCancelled else { return }
            failedLoginAccountIds.insert(request.accountId)
            servers?.markFailed(id: request.accountId, message: error.message)
            return
        }
        guard !Task.isCancelled, isWanted(request.accountId) else { return }
        await servers?.reconnect(id: request.accountId)
    }

    private func isWanted(_ accountId: UUID) -> Bool {
        servers?.enabledServers.contains { $0.id == accountId } ?? false
    }

    private func httpTarget(of account: CustomAccount) -> URL? {
        guard case .mcp(let config) = account.kind, case .http(let url, let headers) = config.transport,
            !headers.contains(where: { $0.name.lowercased() == "authorization" })
        else { return nil }
        return CustomAccountValidator.parsedUrl(url)
    }
}
