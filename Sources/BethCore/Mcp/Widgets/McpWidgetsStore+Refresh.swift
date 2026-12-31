import CryptoKit
import Foundation

extension McpWidget {
    fileprivate func sameRequest(as other: McpWidget) -> Bool {
        serverId == other.serverId && toolName == other.toolName && arguments == other.arguments
    }
}

extension McpWidgetsStore {
    public func viewerAppeared(_ placement: McpWidgetPlacement) {
        visibleCounts[placement, default: 0] += 1
        Task { await refreshDueWidgets() }
    }

    public func viewerDisappeared(_ placement: McpWidgetPlacement) {
        visibleCounts[placement] = max((visibleCounts[placement] ?? 0) - 1, 0)
    }

    public func start() {
        load()
        poller.start()
    }

    public func stop() {
        poller.stop()
    }

    public func refreshDueWidgets() async {
        guard !isRefreshingDue else { return }
        isRefreshingDue = true
        defer { isRefreshingDue = false }
        let now = dependencies.now()
        let visible = Set(visibleCounts.filter { $0.value > 0 }.keys)
        let due = widgets.filter { widget in
            guard widget.isScheduledRunApproved else { return false }
            guard widget.notifiesOnChange || !widget.placements.isDisjoint(with: visible) else { return false }
            guard let last = lastAttempts[widget.id] else { return true }
            return now.timeIntervalSince(last) >= widget.refreshInterval
        }
        for widget in due where !Task.isCancelled { await run(id: widget.id, isScheduled: true) }
    }

    public func refresh(id: UUID) async {
        await run(id: id, isScheduled: false)
    }

    private func run(id: UUID, isScheduled: Bool) async {
        guard let widget = widget(id: id), !isScheduled || widget.isScheduledRunApproved else { return }
        lastAttempts[id] = dependencies.now()
        guard servers.enabledServers.contains(where: { $0.id == widget.serverId }) else {
            states[id] = .serverMissing
            return
        }
        let isReady = await prepareServer(for: widget)
        guard !Task.isCancelled else {
            lastAttempts[id] = nil
            return
        }
        guard isReady else { return }
        if fullTexts[id] == nil { states[id] = .loading }
        guard let authorization = authorization(for: widget, isScheduled: isScheduled) else {
            if states[id] == .loading { states[id] = nil }
            lastAttempts[id] = nil
            return
        }
        let outcome = await servers.run(authorization, recordsResult: false)
        guard let current = self.widget(id: id), current.sameRequest(as: widget) else { return }
        switch outcome {
        case .busy: lastAttempts[id] = nil
        case .cancelled:
            lastAttempts[id] = nil
            if states[id] == .loading { states[id] = nil }
        case .failed(let message): states[id] = .failed(message: message)
        case .finished(let result): apply(result, to: current)
        }
    }

    private func authorization(for widget: McpWidget, isScheduled: Bool) -> McpRunAuthorization? {
        guard isScheduled else { return .readOnlyRun(McpRunRequest(widget: widget)) }
        guard let current = self.widget(id: widget.id), current.sameRequest(as: widget) else { return nil }
        return .approvedSchedule(of: current)
    }

    private func prepareServer(for widget: McpWidget) async -> Bool {
        let id = widget.id
        let serverId = widget.serverId
        switch servers.state(for: serverId) {
        case .idle, .needsConfirmation:
            await servers.connect(id: serverId)
        case .failed:
            guard !servers.isFaulted else {
                states[id] = .failed(message: "MCP servers are stopped. Use Retry to start them again.")
                return false
            }
            await servers.connect(id: serverId)
        default: break
        }
        guard !Task.isCancelled else { return false }
        switch servers.state(for: serverId) {
        case .needsConfirmation:
            states[id] = .needsConfirmation
            return false
        case .connecting:
            lastAttempts[id] = nil
            return false
        case .failed(let message, _):
            states[id] = .failed(message: message)
            return false
        case .missingSecret:
            states[id] = .failed(message: "A secret value or the URL of this server is missing.")
            return false
        case .needsLogin:
            states[id] = .failed(message: McpLoginCoordinator.unavailableMessage)
            return false
        case .idle:
            states[id] = .failed(message: "The server is not connected.")
            return false
        case .connected(_, let tools):
            guard let tool = tools.first(where: { $0.name == widget.toolName }) else {
                states[id] = .failed(message: "The server no longer offers this tool.")
                return false
            }
            guard McpToolRisk.classify(tool) == .readOnly else {
                states[id] = .failed(message: "The tool is no longer read-only.")
                return false
            }
            return true
        }
    }

    private func apply(_ result: McpToolResult, to widget: McpWidget) {
        let text = McpResultDisplay(result: result).text
        if result.isError {
            states[widget.id] = .failed(message: String(text.prefix(Self.previewCharacterLimit)))
            return
        }
        let hash = Self.digest(of: text)
        let previous = lastHashes[widget.id]
        lastHashes[widget.id] = hash
        fullTexts[widget.id] = text
        states[widget.id] = .loaded(text: String(text.prefix(Self.previewCharacterLimit)), at: dependencies.now())
        if let previous, previous != hash, widget.notifiesOnChange { dependencies.notifyChange(widget) }
    }

    static func digest(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
