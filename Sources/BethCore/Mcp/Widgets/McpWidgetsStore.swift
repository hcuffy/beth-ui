import Foundation
import Observation

public struct McpWidgetsDependencies: Sendable {
    public var storage: McpWidgetsStorage
    public var now: @Sendable () -> Date
    public var notifyChange: @MainActor @Sendable (McpWidget) -> Void
    public var tickInterval: Duration
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(
        storage: McpWidgetsStorage = McpWidgetsStorage(), now: @escaping @Sendable () -> Date = { Date() },
        notifyChange: @escaping @MainActor @Sendable (McpWidget) -> Void = { _ in }, tickInterval: Duration = .seconds(30)
    ) {
        self.storage = storage
        self.now = now
        self.notifyChange = notifyChange
        self.tickInterval = tickInterval
    }
}

@MainActor
@Observable
public final class McpWidgetsStore {
    public static let previewCharacterLimit = 2_000

    public internal(set) var widgets: [McpWidget] = []
    public internal(set) var states: [UUID: McpWidgetState] = [:]
    public internal(set) var storageProblem: String?

    @ObservationIgnored let servers: McpServersStore
    @ObservationIgnored let dependencies: McpWidgetsDependencies
    @ObservationIgnored var lastAttempts: [UUID: Date] = [:]
    @ObservationIgnored var lastHashes: [UUID: String] = [:]
    @ObservationIgnored var fullTexts: [UUID: String] = [:]
    @ObservationIgnored var visibleCounts: [McpWidgetPlacement: Int] = [:]
    @ObservationIgnored let supervisor: FeatureSupervisor
    @ObservationIgnored lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .mcpWidgets, interval: dependencies.tickInterval, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.refreshDueWidgets()
    }
    @ObservationIgnored var isRefreshingDue = false
    @ObservationIgnored private var isLoaded = false

    public init(servers: McpServersStore, dependencies: McpWidgetsDependencies) {
        self.servers = servers
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.mcpWidgets)
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        do {
            widgets = try dependencies.storage.load()
        } catch {
            storageProblem = error.message
        }
    }

    public var isPinningDisabled: Bool { storageProblem != nil }

    public func widgets(placedIn placement: McpWidgetPlacement) -> [McpWidget] {
        widgets.filter { $0.placements.contains(placement) }
    }

    public var inboxWidgets: [McpWidget] {
        widgets.filter { $0.placements.contains(.inbox) || !$0.isScheduledRunApproved }
    }

    public func serverName(of widget: McpWidget) -> String? {
        servers.enabledServers.first { $0.id == widget.serverId }?.name
    }

    public func widget(id: UUID) -> McpWidget? {
        widgets.first { $0.id == id }
    }

    public func isPinned(serverId: UUID, toolName: String) -> Bool {
        widgets.contains { $0.serverId == serverId && $0.toolName == toolName }
    }

    public func state(for id: UUID) -> McpWidgetState {
        guard let widget = widget(id: id) else { return .idle }
        guard servers.enabledServers.contains(where: { $0.id == widget.serverId }) else { return .serverMissing }
        return states[id] ?? .idle
    }

    public func fullText(for id: UUID) -> String? {
        fullTexts[id]
    }

    public func pin(_ widget: McpWidget, tool: McpToolDescriptor) throws(McpWidgetError) {
        try ensureStorageAvailable()
        guard !widget.placements.isEmpty else { throw .noPlacement }
        switch McpWidgetEligibility.evaluate(tool: tool, arguments: widget.arguments) {
        case .allowed: break
        case .notReadOnly: throw .notReadOnly
        case .secretLike(let field): throw .secretLike(field)
        }
        var approved = widget
        approved.scheduledRunApproval = widget.currentRunApproval
        try persist(widgets + [approved])
    }

    public func update(_ widget: McpWidget) throws(McpWidgetError) {
        try ensureStorageAvailable()
        guard !widget.placements.isEmpty else { throw .noPlacement }
        guard let index = widgets.firstIndex(where: { $0.id == widget.id }) else { throw .unknownWidget }
        var changed = widgets
        let previous = changed[index]
        changed[index] = widget
        try persist(changed)
        if previous.arguments != widget.arguments || previous.toolName != widget.toolName || previous.serverId != widget.serverId {
            forgetResult(of: widget.id)
        }
    }

    public func approveScheduledRefresh(of reviewed: McpWidget) throws(McpWidgetError) {
        try ensureStorageAvailable()
        guard let index = widgets.firstIndex(where: { $0.id == reviewed.id }), let approval = reviewed.currentRunApproval,
            widgets[index].currentRunApproval == approval
        else { throw .unknownWidget }
        var changed = widgets
        changed[index].scheduledRunApproval = approval
        try persist(changed)
        lastAttempts[reviewed.id] = nil
    }

    public func unpin(id: UUID) throws(McpWidgetError) {
        try ensureStorageAvailable()
        try persist(widgets.filter { $0.id != id })
        forgetResult(of: id)
    }

    private func forgetResult(of id: UUID) {
        states[id] = nil
        lastAttempts[id] = nil
        lastHashes[id] = nil
        fullTexts[id] = nil
    }

    private func ensureStorageAvailable() throws(McpWidgetError) {
        load()
        if let storageProblem { throw .storageUnavailable(storageProblem) }
    }

    private func persist(_ changed: [McpWidget]) throws(McpWidgetError) {
        do {
            try dependencies.storage.save(changed)
        } catch {
            throw .saveFailed(error.message)
        }
        widgets = changed
    }
}
