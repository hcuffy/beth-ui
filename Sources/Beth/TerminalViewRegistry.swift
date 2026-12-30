import AppKit
import BethCore
import SwiftTerm

@MainActor
final class TerminalViewRegistry: NSObject, LocalProcessTerminalViewDelegate {
    private let store: TerminalSessionStore
    private var views: [UUID: LocalProcessTerminalView] = [:]
    private var identifiers: [ObjectIdentifier: UUID] = [:]
    private var clipboardGuards: [UUID: TerminalClipboardGuard] = [:]
    private var appliedThemes: [UUID: TerminalTheme] = [:]
    private(set) var theme = TerminalTheme(style: TerminalStyle(appearance: .system, fontSize: TerminalStyle.defaultFontSize, systemIsDark: true))
    let display: DisplayPreferences

    private static let scrollbackLines = 10000
    private static let helperDirectory = HelperInstaller.bundledDirectory(bundlePath: Bundle.main.bundlePath)

    init(store: TerminalSessionStore, display: DisplayPreferences) {
        self.store = store
        self.display = display
        super.init()
        store.isTabBusy = { [weak self] identifier in self?.isRunningProgram(in: identifier) ?? false }
        store.confirmEndingPrograms = { TerminalCloseConfirmation.confirm($0, ending: $1) }
    }

    private func isRunningProgram(in identifier: UUID) -> Bool {
        guard let process = views[identifier]?.process, process.running else { return false }
        guard case .success(let descriptor?) = process.duplicatePrimaryDescriptor() else { return false }
        defer { close(descriptor) }
        return TerminalForeground(shellProcessId: process.shellPid, terminalDescriptor: descriptor).isRunningProgram
    }

    func update(style: TerminalStyle) {
        guard style != theme.style else { return }
        theme = TerminalTheme(style: style)
        for (identifier, view) in views {
            theme.apply(to: view, replacing: appliedThemes[identifier])
            appliedThemes[identifier] = theme
        }
    }

    var isTerminalFocused: Bool {
        NSApplication.shared.keyWindow?.firstResponder is TerminalView
    }

    func view(for tab: TerminalTab) -> LocalProcessTerminalView {
        if let existing = views[tab.id] {
            return existing
        }
        var options = TerminalOptions.default
        options.scrollback = Self.scrollbackLines
        let created = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 240), font: nil, options: options)
        created.processDelegate = self
        let clipboardGuard = TerminalClipboardGuard(view: created)
        created.terminalDelegate = clipboardGuard
        clipboardGuards[tab.id] = clipboardGuard
        theme.apply(to: created, replacing: nil)
        appliedThemes[tab.id] = theme
        views[tab.id] = created
        identifiers[ObjectIdentifier(created)] = tab.id
        start(created, for: tab)
        return created
    }

    func syncWithTabs(_ tabs: [TerminalTab]) {
        let liveIdentifiers = Set(tabs.map(\.id))
        for (identifier, view) in views where !liveIdentifiers.contains(identifier) {
            view.terminate()
            view.removeFromSuperview()
            identifiers[ObjectIdentifier(view)] = nil
            clipboardGuards[identifier] = nil
            appliedThemes[identifier] = nil
            views[identifier] = nil
        }
    }

    private func start(_ view: LocalProcessTerminalView, for tab: TerminalTab) {
        let environment = ProcessInfo.processInfo.environment.merging(tab.environment) { _, override in override }
        view.startProcess(
            executable: TerminalLaunch.executable(for: tab.launchCommand, environment: environment),
            args: TerminalLaunch.shellArguments(for: tab.launchCommand),
            environment: TerminalLaunch.shellEnvironment(base: environment, helperDirectory: Self.helperDirectory),
            currentDirectory: tab.workingDirectory
        )
    }

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        let key = ObjectIdentifier(source)
        Task { @MainActor in
            if let identifier = identifiers[key] {
                store.setTitle(title, for: identifier)
            }
        }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        let key = ObjectIdentifier(source)
        Task { @MainActor in
            if let identifier = identifiers[key] {
                store.markProcessEnded(id: identifier)
            }
        }
    }
}
