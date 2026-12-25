import Foundation

public struct VoiceTabClose: Equatable, Sendable {
    public let id: UUID
    public let name: String

    @MainActor
    public init?(store: TerminalSessionStore) {
        guard let tab = store.selectedTab else { return nil }
        id = tab.id
        name = ControlCharacterSanitizer.singleLine(tab.title)
    }

    public var effect: String { "Close terminal tab \"\(name)\"." }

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
