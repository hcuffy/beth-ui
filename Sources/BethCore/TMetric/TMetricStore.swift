import Foundation
import Observation

public enum TMetricConnectionState: Equatable, Sendable {
    case notLinked
    case serverMissing
    case needsConfirmation(commandLine: String)
    case idle
    case connecting
    case connected(toolCount: Int)
    case failed(message: String)
}

public struct TMetricStoreDependencies: Sendable {
    public var tester: CustomAccountTester
    public var makeClient: @Sendable (McpLaunchSpec) -> any McpToolClient
    public var pollInterval: Duration
    public var isAllowed: @MainActor @Sendable () -> Bool = { true }
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public static let defaultPollInterval: Duration = .seconds(60)

    public init(
        tester: CustomAccountTester, makeClient: @escaping @Sendable (McpLaunchSpec) -> any McpToolClient,
        pollInterval: Duration = TMetricStoreDependencies.defaultPollInterval
    ) {
        self.tester = tester
        self.makeClient = makeClient
        self.pollInterval = pollInterval
    }
}

@MainActor
@Observable
public final class TMetricStore {
    public private(set) var state: TMetricConnectionState = .notLinked
    public private(set) var timer: TMetricTimer?
    public private(set) var hasLoadedTimer = false
    public private(set) var testResult: CustomTestResult?
    public private(set) var isTesting = false

    @ObservationIgnored public var onTimerReading: (@MainActor (TMetricTimerReading) -> Void)?
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let accounts: CustomAccountsStore
    @ObservationIgnored private let dependencies: TMetricStoreDependencies
    @ObservationIgnored private var client: (any McpToolClient)?
    @ObservationIgnored private var clientSpec: McpLaunchSpec?
    @ObservationIgnored var viewerCount = 0
    @ObservationIgnored var pollsInBackground = false
    @ObservationIgnored private var isRefreshingTimer = false
    @ObservationIgnored public let supervisor: FeatureSupervisor
    @ObservationIgnored lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .tmetric, interval: dependencies.pollInterval, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        try await self?.refreshTimerOnce()
    }

    public init(settings: AppSettings, accounts: CustomAccountsStore, dependencies: TMetricStoreDependencies) {
        self.settings = settings
        self.accounts = accounts
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.tmetric)
        updateIdleState()
    }

    public var linkedAccount: CustomAccount? {
        guard let id = settings.tmetricMcpServerId else { return nil }
        return accounts.accounts.first { $0.id == id }
    }

    public var selectableServers: [CustomAccount] {
        accounts.mcpServers.filter(Self.isStdio)
    }

    public static func isStdio(_ account: CustomAccount) -> Bool {
        guard case .mcp(let config) = account.kind, case .stdio = config.transport else { return false }
        return true
    }

    public func link(serverId: UUID?) {
        guard serverId != settings.tmetricMcpServerId else { return }
        settings.tmetricMcpServerId = serverId
        resetSession()
        if viewerCount > 0 { Task { await refreshTimer() } }
    }

    public func confirmCommandAndRefresh() async {
        if case .needsConfirmation(let line) = state, let account = linkedAccount, accounts.commandLineNeedingConfirmation(for: account) == line {
            accounts.confirmCommandLine(for: account)
        }
        await refreshTimer()
    }

    public func refreshTimer() async {
        if supervisor.health(of: .tmetric).isFaulted { await supervisor.resume(.tmetric) }
        await supervisor.perform(.tmetric) { try await self.refreshTimerOnce() }
    }

    func refreshTimerOnce() async throws {
        guard !isRefreshingTimer else { throw OperationSkipped() }
        isRefreshingTimer = true
        defer { isRefreshingTimer = false }
        guard let service = prepareService() else {
            onTimerReading?(.unavailable(Self.stateText(state)))
            return
        }
        if case .connected = state {} else { state = .connecting }
        do {
            let summary = try await service.connect()
            timer = try await service.activeTimer()
            hasLoadedTimer = true
            state = .connected(toolCount: summary.toolCount)
            onTimerReading?(timer.map(TMetricTimerReading.running) ?? .stopped)
        } catch {
            if Task.isCancelled || error is CancellationError { throw error }
            timer = nil
            hasLoadedTimer = false
            state = .failed(message: Self.message(for: error))
            onTimerReading?(.unavailable(Self.stateText(state)))
            throw error
        }
    }

    @discardableResult
    public func startTimer(note: String) async -> Bool {
        guard let service = prepareService() else { return false }
        var didStop = false
        do {
            _ = try await service.connect()
            if try await service.activeTimer() != nil {
                try await service.stopTimer()
                didStop = true
            }
            try await service.startTimer(note: note)
        } catch {
            if didStop {
                timer = nil
                onTimerReading?(.stopped)
            }
            state = .failed(message: Self.message(for: error))
            return false
        }
        await refreshTimer()
        return true
    }

    @discardableResult
    public func stopTimer() async -> Bool {
        guard let service = prepareService() else { return false }
        do {
            _ = try await service.connect()
            try await service.stopTimer()
        } catch {
            state = .failed(message: Self.message(for: error))
            return false
        }
        await refreshTimer()
        return true
    }

    public func runTest() async {
        guard !isTesting, let service = prepareService() else { return }
        isTesting = true
        testResult = nil
        defer { isTesting = false }
        do {
            let summary = try await service.connect()
            let found = try await service.activeTimer()
            timer = found
            hasLoadedTimer = true
            state = .connected(toolCount: summary.toolCount)
            testResult = Self.result(for: found)
        } catch {
            state = .failed(message: Self.message(for: error))
            testResult = CustomTestResult(isSuccess: false, summary: Self.message(for: error))
        }
    }

    public func accountsDidLoad() {
        guard case .serverMissing = state else { return }
        updateIdleState()
    }

    private func prepareService() -> TMetricService? {
        guard dependencies.isAllowed() else {
            updateIdleState()
            return nil
        }
        guard settings.tmetricMcpServerId != nil else {
            state = .notLinked
            return nil
        }
        guard let account = linkedAccount, case .mcp(let config) = account.kind, Self.isStdio(account) else {
            state = .serverMissing
            return nil
        }
        guard config.isEnabled else {
            state = .failed(message: "The linked MCP server is disabled.")
            return nil
        }
        if let line = accounts.commandLineNeedingConfirmation(for: account) {
            state = .needsConfirmation(commandLine: line)
            return nil
        }
        guard case .stdio(let spec)? = dependencies.tester.mcpRequest(for: config, pending: [:]) else {
            state = .failed(message: "A secret value of the linked MCP server is missing.")
            return nil
        }
        if clientSpec != spec { resetClient() }
        let active = client ?? dependencies.makeClient(spec)
        client = active
        clientSpec = spec
        return TMetricService(client: active)
    }

    private func resetSession() {
        resetClient()
        timer = nil
        hasLoadedTimer = false
        testResult = nil
        updateIdleState()
    }

    private func resetClient() {
        let old = client
        client = nil
        clientSpec = nil
        if let old { Task { await old.shutdown() } }
    }

    private func updateIdleState() {
        guard settings.tmetricMcpServerId != nil else {
            state = .notLinked
            return
        }
        state = linkedAccount == nil ? .serverMissing : .idle
    }
}

extension TMetricStore {
    public nonisolated static func canLink(_ server: DiscoveredMcpServer) -> Bool {
        if case .stdio = server.transport { return true }
        return false
    }
}
