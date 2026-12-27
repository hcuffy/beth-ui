import Foundation
import Observation

public struct ConnectedServices: Equatable, Sendable {
    public var hasTaskSource: Bool
    public var hasSlack: Bool
    public var hasTMetric: Bool
    public var hasCalendar: Bool
    public var hasMcpServers: Bool
    public var isInsightsEnabled: Bool

    public static let none = ConnectedServices(hasTaskSource: false, hasSlack: false, hasTMetric: false, hasCalendar: false, hasMcpServers: false)

    public init(
        hasTaskSource: Bool, hasSlack: Bool, hasTMetric: Bool, hasCalendar: Bool, hasMcpServers: Bool, isInsightsEnabled: Bool = false
    ) {
        self.hasTaskSource = hasTaskSource
        self.hasSlack = hasSlack
        self.hasTMetric = hasTMetric
        self.hasCalendar = hasCalendar
        self.hasMcpServers = hasMcpServers
        self.isInsightsEnabled = isInsightsEnabled
    }
}

public struct ConnectionProbes {
    public var mcpServerIds: @MainActor () -> [UUID]
    public var calendarAccessGranted: @MainActor () -> Bool

    public init(mcpServerIds: @escaping @MainActor () -> [UUID], calendarAccessGranted: @escaping @MainActor () -> Bool) {
        self.mcpServerIds = mcpServerIds
        self.calendarAccessGranted = calendarAccessGranted
    }
}

public struct ConnectionSources {
    public var secretStore: any SecretStore
    public var settings: AppSettings
    public var probes: ConnectionProbes

    public init(secretStore: any SecretStore, settings: AppSettings, probes: ConnectionProbes) {
        self.secretStore = secretStore
        self.settings = settings
        self.probes = probes
    }
}

@MainActor
@Observable
public final class ConnectionStatus {
    private var savedTokens: Set<Integration> = []
    @ObservationIgnored private let sources: ConnectionSources
    @ObservationIgnored private var tokenReadGeneration = 0

    public init(sources: ConnectionSources) {
        self.sources = sources
    }

    public var services: ConnectedServices {
        let serverIds = sources.probes.mcpServerIds()
        return ConnectedServices(
            hasTaskSource: !savedTokens.isDisjoint(with: [.github, .gitlab, .linear]),
            hasSlack: savedTokens.contains(.slack),
            hasTMetric: sources.settings.tmetricMcpServerId.map { serverIds.contains($0) } ?? false,
            hasCalendar: sources.settings.calendarRemindersEnabled && sources.probes.calendarAccessGranted(),
            hasMcpServers: !serverIds.isEmpty,
            isInsightsEnabled: sources.settings.insights.isEnabled
        )
    }

    public func refreshTokens() {
        tokenReadGeneration += 1
        apply(Self.storedTokens(in: sources.secretStore))
    }

    public func refreshTokensInBackground() async {
        tokenReadGeneration += 1
        let generation = tokenReadGeneration
        let secretStore = sources.secretStore
        let found = await Task.detached { Self.storedTokens(in: secretStore) }.value
        guard generation == tokenReadGeneration else { return }
        apply(found)
    }

    private func apply(_ found: Set<Integration>) {
        if found != savedTokens { savedTokens = found }
    }

    private nonisolated static func storedTokens(in secretStore: any SecretStore) -> Set<Integration> {
        Set(Integration.allCases.filter { secretStore.hasToken(for: $0) })
    }
}

public final class NotifyingSecretStore: SecretStore {
    private let base: any SecretStore
    private let onChange: @Sendable (String) -> Void

    public init(base: any SecretStore, onChange: @escaping @Sendable (String) -> Void) {
        self.base = base
        self.onChange = onChange
    }

    public func readSecret(account: String) throws(SecretStoreError) -> String? {
        try base.readSecret(account: account)
    }

    public func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {
        try base.saveSecret(secret, account: account)
        onChange(account)
    }

    public func deleteSecret(account: String) throws(SecretStoreError) {
        defer { onChange(account) }
        try base.deleteSecret(account: account)
    }

    public func hasSecret(account: String) -> Bool {
        base.hasSecret(account: account)
    }
}
