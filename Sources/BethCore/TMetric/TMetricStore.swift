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
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var pollsInBackground = false
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    public init(settings: AppSettings, accounts: CustomAccountsStore, dependencies: TMetricStoreDependencies) {
        self.settings = settings
        self.accounts = accounts
        self.dependencies = dependencies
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
        if case .needsConfirmation(let line) = state { accounts.confirmCommandLine(line) }
        await refreshTimer()
    }

    public func refreshTimer() async {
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
            timer = nil
            hasLoadedTimer = false
            state = .failed(message: Self.message(for: error))
            onTimerReading?(.unavailable(Self.stateText(state)))
        }
    }

    public func startTimer(note: String) async {
        guard let service = prepareService() else { return }
        do {
            _ = try await service.connect()
            if try await service.activeTimer() != nil { try await service.stopTimer() }
            try await service.startTimer(note: note)
        } catch {
            state = .failed(message: Self.message(for: error))
            return
        }
        await refreshTimer()
    }

    public func stopTimer() async {
        guard let service = prepareService() else { return }
        do {
            _ = try await service.connect()
            try await service.stopTimer()
        } catch {
            state = .failed(message: Self.message(for: error))
            return
        }
        await refreshTimer()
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

    public func viewerAppeared() {
        viewerCount += 1
        guard viewerCount == 1 else { return }
        startPolling()
    }

    public func viewerDisappeared() {
        viewerCount = max(0, viewerCount - 1)
        guard viewerCount == 0, !pollsInBackground else { return }
        pollTask?.cancel()
        pollTask = nil
    }

    public func startBackgroundPolling() {
        guard !pollsInBackground else { return }
        pollsInBackground = true
        guard pollTask == nil else { return }
        startPolling()
    }

    public func stopBackgroundPolling() {
        pollsInBackground = false
        guard viewerCount == 0 else { return }
        pollTask?.cancel()
        pollTask = nil
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self, interval = dependencies.pollInterval] in
            while !Task.isCancelled {
                await self?.refreshTimer()
                try? await Task.sleep(for: interval)
            }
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
