import AppKit
import BethCore

@MainActor
struct PaletteEntryBuilder {
    static let titleLimit = 80

    let context: PaletteContext

    func entries() -> [PaletteEntry] {
        navigation() + actions() + agents() + tasks() + projects() + mcpTools() + plugins()
    }

    static func clean(_ text: String) -> String {
        String(ControlCharacterSanitizer.singleLine(text).prefix(titleLimit))
    }

    func navigation() -> [PaletteEntry] {
        SidebarSection.visible(with: context.services).map { section in
            let item = PaletteItem(id: "go:\(section.id)", title: "Go to \(section.title)", group: .navigation)
                .adding(shortcut: "⌘\(section.shortcutKey)", keywords: ["open", "section", "show"])
            return PaletteEntry(item: item) { context.appModel.selection = section }
        }
    }

    private struct ActionSpec {
        var id: String
        var title: String
        var shortcut: String?
        var keywords: [String]
    }

    private func actions() -> [PaletteEntry] {
        let terminal = context.opener.terminalStore
        var result = [
            action(ActionSpec(id: "new-tab", title: "New terminal tab", shortcut: AppShortcut.newTerminalTab.keys, keywords: ["shell", "console"])) {
                context.opener.openNewTab()
            },
            action(
                ActionSpec(
                    id: "toggle-terminal", title: terminal.isDrawerVisible ? "Hide terminal" : "Show terminal",
                    shortcut: AppShortcut.toggleTerminal.keys,
                    keywords: ["drawer", "console"])
            ) { terminal.toggleDrawer() },
            action(ActionSpec(id: "close-tab", title: "Close terminal tab", shortcut: AppShortcut.closeTerminalTab.keys, keywords: ["shell"])) {
                terminal.closeSelectedTab()
            },
        ]
        if let waiting = AttentionOrder.mostUrgent(context.coordinator.sessionsStore.attentionSessions) {
            result.append(
                action(ActionSpec(id: "jump-waiting", title: "Jump to waiting agent", shortcut: nil, keywords: ["agent", "waiting", "permission"])) {
                    context.coordinator.activate(waiting)
                })
        }
        if context.services.hasTaskSource {
            result.append(
                action(
                    ActionSpec(id: "refresh-tasks", title: "Refresh tasks", shortcut: AppShortcut.refreshTasks.keys, keywords: ["reload", "issues"])
                ) {
                    Task { await context.tasksCoordinator.store.refresh() }
                })
        }
        if VoiceCoordinator.shared.isEnabled {
            result.append(
                action(ActionSpec(id: "voice", title: "Start voice input", shortcut: nil, keywords: ["microphone", "speak", "dictate", "talk"])) {
                    VoiceCoordinator.shared.toggleFromButton()
                })
        }
        if context.services.hasTMetric {
            result += TimerPaletteEntries.items().map { item in
                PaletteEntry(item: item) { context.appModel.timerRequest = TimerPaletteEntries.request(forItemId: item.id) }
            }
        }
        result.append(
            action(ActionSpec(id: "settings", title: "Open Settings", shortcut: "⌘,", keywords: ["preferences", "accounts"])) {
                context.openSettings()
            })
        result.append(
            action(ActionSpec(id: "dock-icon", title: "Toggle Dock icon", shortcut: nil, keywords: ["dock", "menu bar"])) { toggleDockIcon() })
        return result
    }

    private func action(_ spec: ActionSpec, run: @escaping @MainActor () -> Void) -> PaletteEntry {
        PaletteEntry(
            item: PaletteItem(id: "action:\(spec.id)", title: spec.title, group: .action).adding(shortcut: spec.shortcut, keywords: spec.keywords),
            run: run)
    }

    private func toggleDockIcon() {
        context.settings.showDockIcon.toggle()
        ActivationPolicy.apply()
    }
}
