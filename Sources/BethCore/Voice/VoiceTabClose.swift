import Foundation

public struct VoiceTabClose: Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let isRunningProgram: Bool

    @MainActor
    public init?(store: TerminalSessionStore) {
        guard let tab = store.selectedTab else { return nil }
        id = tab.id
        name = ControlCharacterSanitizer.singleLine(tab.title)
        isRunningProgram = store.isTabBusy(tab.id)
    }

    public var effect: String {
        let close = "Close terminal tab \"\(name)\"."
        return isRunningProgram ? "\(close) A program is still running in it and will be ended." : close
    }

    @MainActor
    public func close(in store: TerminalSessionStore) -> String? {
        guard store.tabs.contains(where: { $0.id == id }) else { return "The terminal tab \"\(name)\" is already closed." }
        guard store.selectedTabId == id else { return "\"\(name)\" is no longer the selected tab. Nothing was closed." }
        store.closeTab(id: id)
        return nil
    }
}

extension TerminalSessionStore {
    public func drawerRestorer() -> @MainActor () -> Void {
        let wasVisible = isDrawerVisible
        return { [weak self] in self?.isDrawerVisible = wasVisible }
    }
}
