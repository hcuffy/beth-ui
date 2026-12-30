import Foundation
import Observation

public struct TerminalTab: Identifiable, Sendable, Equatable {
    public let id = UUID()
    public var title: String
    public let workingDirectory: String
    public let launchCommand: TerminalLaunchCommand?
    public var environment: [String: String] = [:]
    public var status: AgentStatus?
    public var isProcessAlive: Bool

    public init(workingDirectory: String, launchCommand: TerminalLaunchCommand? = nil, title: String? = nil) {
        self.workingDirectory = workingDirectory
        self.launchCommand = launchCommand
        self.title = ControlCharacterSanitizer.singleLine(title ?? TerminalTab.defaultTitle(for: workingDirectory))
        self.status = nil
        self.isProcessAlive = true
    }

    public var tooltip: String { "\(title)\n\(workingDirectory)" }

    public static func defaultTitle(for workingDirectory: String) -> String {
        let name = URL(fileURLWithPath: workingDirectory).lastPathComponent
        return name.isEmpty || name == "/" ? "zsh" : name
    }
}

public struct TerminalTabRequest: Sendable, Equatable {
    public let workingDirectory: String
    public let launchCommand: TerminalLaunchCommand?
    public let environment: [String: String]

    public init(workingDirectory: String, launchCommand: TerminalLaunchCommand? = nil, environment: [String: String] = [:]) {
        self.workingDirectory = workingDirectory
        self.launchCommand = launchCommand
        self.environment = environment
    }
}

@MainActor
@Observable
public final class TerminalSessionStore {
    public static let minimumDrawerHeight: Double = 140
    public static let defaultDrawerHeight: Double = 260
    public static let maximumTitleLength = 80

    private static let drawerHeightKey = "terminalDrawerHeight"

    @ObservationIgnored private let userDefaults: UserDefaults

    public private(set) var tabs: [TerminalTab] = []
    public var selectedTabId: UUID?
    public var launchErrorMessage: String?

    public var isDrawerVisible = false

    @ObservationIgnored public var isTabBusy: @MainActor (UUID) -> Bool = { _ in false }
    @ObservationIgnored public var confirmEndingPrograms: @MainActor ([TerminalTab], TerminalEnding) -> Bool = { _, _ in true }

    public var drawerHeight: Double {
        didSet {
            let clamped = max(Self.minimumDrawerHeight, drawerHeight)
            if clamped != drawerHeight {
                drawerHeight = clamped
            }
            userDefaults.set(drawerHeight, forKey: Self.drawerHeightKey)
        }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let stored = userDefaults.double(forKey: Self.drawerHeightKey)
        drawerHeight = stored >= Self.minimumDrawerHeight ? stored : Self.defaultDrawerHeight
    }

    public var selectedTab: TerminalTab? {
        tabs.first { $0.id == selectedTabId }
    }

    @discardableResult
    public func openTab(_ request: TerminalTabRequest) -> UUID {
        var tab = TerminalTab(workingDirectory: request.workingDirectory, launchCommand: request.launchCommand)
        tab.environment = request.environment
        tabs.append(tab)
        selectedTabId = tab.id
        isDrawerVisible = true
        return tab.id
    }

    public func closeTab(id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: index)
        if selectedTabId == id {
            selectedTabId = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id
        }
        if tabs.isEmpty {
            isDrawerVisible = false
        }
    }

    public var hasTabs: Bool { !tabs.isEmpty }

    public func requestCloseTab(id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        if isTabBusy(id), !confirmEndingPrograms([tab], .closing) { return }
        closeTab(id: id)
    }

    public func requestCloseSelectedTab() {
        if let selectedTabId {
            requestCloseTab(id: selectedTabId)
        }
    }

    public func confirmQuit() -> Bool {
        let busy = tabs.filter { isTabBusy($0.id) }
        return busy.isEmpty || confirmEndingPrograms(busy, .quitting)
    }

    public func selectAdjacentTab(offset: Int) {
        guard tabs.count > 1, let index = tabs.firstIndex(where: { $0.id == selectedTabId }) else { return }
        let count = tabs.count
        selectedTabId = tabs[((index + offset) % count + count) % count].id
    }

    public func markProcessEnded(id: UUID) {
        update(id: id) { $0.isProcessAlive = false }
    }

    public func setStatus(_ status: AgentStatus?, for id: UUID) {
        update(id: id) { $0.status = status }
    }

    public func setTitle(_ title: String, for id: UUID) {
        let cleaned = ControlCharacterSanitizer.singleLine(title)
        guard !cleaned.isEmpty else { return }
        update(id: id) { $0.title = String(cleaned.prefix(Self.maximumTitleLength)) }
    }

    public func toggleDrawer() {
        isDrawerVisible.toggle()
    }

    private func update(id: UUID, change: (inout TerminalTab) -> Void) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        change(&tabs[index])
    }
}
