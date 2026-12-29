import Foundation
import Observation

@MainActor
@Observable
public final class McpServersStore {
    public private(set) var states: [UUID: McpServerState] = [:]
    public private(set) var runningServerIds: Set<UUID> = []
    public private(set) var lastResults: [String: McpRunOutcome] = [:]
    public private(set) var connectionAttempts: [UUID: Int] = [:]

    @ObservationIgnored private let accounts: CustomAccountsStore
    @ObservationIgnored private let dependencies: McpServersDependencies
    @ObservationIgnored private var clients: [UUID: any McpToolClient] = [:]
    @ObservationIgnored private var configs: [UUID: CustomMcpConfig] = [:]
    @ObservationIgnored private var currentAttempts: [UUID: UUID] = [:]
    @ObservationIgnored public let supervisor: FeatureSupervisor

    public init(accounts: CustomAccountsStore, dependencies: McpServersDependencies) {
        self.accounts = accounts
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.addResumeHandler(for: .mcpServers) { [weak self] in
            Task { await self?.reconnectFailedServers() }
        }
    }

    public var isFaulted: Bool { supervisor.health(of: .mcpServers).isFaulted }

    public static func resultKey(serverId: UUID, toolName: String) -> String {
        "\(serverId.uuidString)/\(toolName)"
    }

    public var enabledServers: [CustomAccount] {
        accounts.mcpServers.filter { account in
            if case .mcp(let config) = account.kind { config.isEnabled } else { false }
        }
    }

    public var failedCount: Int {
        enabledServers.filter {
            switch states[$0.id] {
            case .failed, .needsLogin: true
            default: false
            }
        }.count
    }

    @ObservationIgnored public var loginCoordinator: McpLoginCoordinator?

    public func state(for id: UUID) -> McpServerState {
        states[id] ?? .idle
    }

    public func sync() async {
        let enabled = enabledServers
        let enabledIds = Set(enabled.map(\.id))
        for id in Set(states.keys).union(clients.keys).subtracting(enabledIds) { await discard(id) }
        for account in enabled {
            guard let config = Self.config(of: account) else { continue }
            if states[account.id] == nil {
                states[account.id] = .idle
            } else if let known = configs[account.id], known != config {
                await discard(account.id)
                states[account.id] = .idle
            }
        }
    }

    public func connectAll() async {
        await sync()
        let pending = enabledServers.map(\.id).filter { id in
            switch state(for: id) {
            case .idle, .needsConfirmation: true
            default: false
            }
        }
        let tasks = pending.map { id in Task { await self.connect(id: id) } }
        for task in tasks { await task.value }
    }

    public func connect(id: UUID) async {
        guard let account = enabledServers.first(where: { $0.id == id }), let config = Self.config(of: account) else { return }
        if state(for: id) == .connecting { return }
        if let line = accounts.commandLineNeedingConfirmation(for: account) {
            await discard(id)
            states[id] = .needsConfirmation(commandLine: line)
            return
        }
        guard let resolved = dependencies.resolveEndpoint(config) else {
            await discard(id)
            states[id] = .missingSecret
            return
        }
        let endpoint = dependencies.tokenSources?.attaching(to: resolved, accountId: id) ?? resolved
        states[id] = .connecting
        let attempt = UUID()
        currentAttempts[id] = attempt
        connectionAttempts[id, default: 0] += 1
        let client = await client(for: id, config: config, endpoint: endpoint)
        guard currentAttempts[id] == attempt else { return }
        do {
            let summary = try await client.connect()
            let tools = try await client.listTools()
            guard isCurrent(id, config: config, attempt: attempt) else { return await client.shutdown() }
            states[id] = .connected(summary, tools)
            connectionAttempts[id] = nil
            supervisor.reportSuccess(for: .mcpServers)
        } catch {
            guard isCurrent(id, config: config, attempt: attempt) else { return await client.shutdown() }
            if case McpTestError.needsLogin(let challenge) = error {
                states[id] = .needsLogin(challenge)
                return
            }
            states[id] = .failed(message: Self.message(for: error), standardErrorTail: await client.lastStandardErrorTail())
            supervisor.report(McpServerFailure(serverName: account.name, cause: error), for: .mcpServers)
        }
    }

    public func reconnect(id: UUID) async {
        if isFaulted { supervisor.clear(.mcpServers) }
        await restart(id: id)
    }

    private func restart(id: UUID) async {
        states[id] = .idle
        currentAttempts[id] = nil
        configs[id] = nil
        if let client = clients.removeValue(forKey: id) { await client.shutdown() }
        await connect(id: id)
    }

    func reconnectFailedServers() async {
        let failed = enabledServers.map(\.id).filter { id in
            if case .failed = state(for: id) { true } else { false }
        }
        for id in failed { await restart(id: id) }
    }

    public func revealedCommandLine(id: UUID) -> String {
        guard let account = enabledServers.first(where: { $0.id == id }) else { return "" }
        return accounts.revealedCommandLine(for: account)
    }

    public func confirmAndConnect(id: UUID) async {
        guard let account = enabledServers.first(where: { $0.id == id }) else { return }
        supervisor.clear(.mcpServers)
        accounts.confirmCommandLine(for: account)
        await connect(id: id)
    }

    public func run(_ authorization: McpRunAuthorization, recordsResult: Bool = true) async -> McpRunOutcome {
        let request = authorization.request
        let id = request.serverId
        guard !runningServerIds.contains(id) else { return .busy }
        guard let client = clients[id], case .connected = state(for: id) else { return .failed("The server is not connected.") }
        if authorization.requiresReadOnlyTool, !isReadOnly(request) { return .failed("This tool needs your confirmation before it runs.") }
        runningServerIds.insert(id)
        defer { runningServerIds.remove(id) }
        let outcome: McpRunOutcome
        do {
            let call = McpToolCall(name: request.toolName, arguments: request.arguments, isSafeToRetry: isReadOnly(request))
            outcome = .finished(try await client.call(call))
        } catch {
            if case McpTestError.needsLogin(let challenge) = error { states[id] = .needsLogin(challenge) }
            outcome = .failed(Self.message(for: error))
        }
        if recordsResult { lastResults[Self.resultKey(serverId: id, toolName: request.toolName)] = outcome }
        return outcome
    }

    private func isReadOnly(_ request: McpRunRequest) -> Bool {
        guard case .connected(_, let tools) = state(for: request.serverId),
            let tool = tools.first(where: { $0.name == request.toolName })
        else { return false }
        return McpToolRisk.classify(tool) == .readOnly
    }

    func markFailed(id: UUID, message: String) {
        guard enabledServers.contains(where: { $0.id == id }) else { return }
        states[id] = .failed(message: ControlCharacterSanitizer.singleLine(message), standardErrorTail: nil)
    }

    public func shutdownAll() async {
        for id in Array(clients.keys) { await discard(id, keepingResults: true) }
        for id in Array(states.keys) { states[id] = .idle }
        currentAttempts = [:]
    }

    private func client(for id: UUID, config: CustomMcpConfig, endpoint: McpEndpoint) async -> any McpToolClient {
        if let existing = clients[id], configs[id] == config { return existing }
        let stale = clients[id]
        let created = dependencies.makeClient(endpoint)
        clients[id] = created
        configs[id] = config
        await stale?.shutdown()
        return created
    }

    private func discard(_ id: UUID, keepingResults: Bool = false) async {
        states[id] = nil
        configs[id] = nil
        currentAttempts[id] = nil
        connectionAttempts[id] = nil
        if !keepingResults { lastResults = lastResults.filter { !$0.key.hasPrefix(id.uuidString) } }
        if let client = clients.removeValue(forKey: id) { await client.shutdown() }
    }

    private func isCurrent(_ id: UUID, config: CustomMcpConfig, attempt: UUID) -> Bool {
        guard currentAttempts[id] == attempt, let account = enabledServers.first(where: { $0.id == id }) else { return false }
        return Self.config(of: account) == config && configs[id] == config
    }

    private static func config(of account: CustomAccount) -> CustomMcpConfig? {
        if case .mcp(let config) = account.kind { config } else { nil }
    }

    private static func message(for error: any Error) -> String {
        if let known = error as? McpTestError { return known.message }
        if error is CancellationError { return McpTestError.closed.message }
        return error.localizedDescription
    }
}
