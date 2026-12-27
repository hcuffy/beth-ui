import BethCore
import SwiftUI

struct MenuBarPanel: View {
    let coordinator: AgentCoordinator
    let opener: TerminalOpener
    let calendarCoordinator: CalendarCoordinator
    let tmetricStore: TMetricStore
    let tasksCoordinator: TasksCoordinator
    let slackCoordinator: SlackCoordinator
    let inboxContext: InboxContext
    let connectionStatus: ConnectionStatus
    @Environment(\.openWindow) private var openWindow
    @State private var blocksHeight: CGFloat?
    @State private var controlsHeight: CGFloat = 0

    private var store: SessionsStore { coordinator.sessionsStore }
    private var services: ConnectedServices { connectionStatus.services }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                blocks.onGeometryChange(for: CGFloat.self, of: \.size.height) { blocksHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: scrollHeight)
            controls.onGeometryChange(for: CGFloat.self, of: \.size.height) { controlsHeight = $0 }
        }
        .padding(16)
        .frame(width: 360)
        .onAppear {
            calendarCoordinator.store.refreshNow()
            tmetricStore.viewerAppeared()
            tasksCoordinator.store.viewerAppeared()
            slackCoordinator.store.viewerAppeared()
        }
        .onDisappear {
            tmetricStore.viewerDisappeared()
            tasksCoordinator.store.viewerDisappeared()
            slackCoordinator.store.viewerDisappeared()
        }
    }

    private var scrollHeight: CGFloat? {
        blocksHeight.map { ScreenFit.panelScrollHeight(content: $0, footer: controlsHeight, visible: NSScreen.main?.visibleFrame.height) }
    }

    private var blocks: some View {
        VStack(alignment: .leading, spacing: 14) {
            SafeModeBanner()
            MenuBarServiceFaults(appModel: inboxContext.appModel)
            ForEach(visibleBlocks, id: \.self) { block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if services.hasSlack || inboxContext.focus.store.isActive {
                FocusMenuBarToggle(coordinator: inboxContext.focus)
            }
            if services.hasSlack || inboxContext.focus.vacation.store.isEnabled {
                VacationMenuBarToggle(coordinator: inboxContext.focus.vacation)
            }
            Divider()
            footer
        }
    }

    private var visibleBlocks: [MenuBarBlock] {
        MenuBarLayout.blocks(for: services).filter { inboxContext.tasks.settings.alerts.isShown(AlertArea(block: $0)) }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            ForEach(Array(footerItems.chunked(into: 3).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(row) { item in
                        footerButton(item)
                    }
                }
            }
            NotificationMuteMenu(settings: inboxContext.tasks.settings)
        }
    }

    private var footerItems: [FooterItem] {
        var items = [
            FooterItem(id: "open", title: "Open Beth", tooltip: "Open the main window", shortcut: .defaultAction) {
                openWindow(id: "main")
                NSApplication.shared.activate()
            },
            FooterItem(
                id: "palette", title: "Commands", tooltip: AppShortcut.commandPalette.tooltip, shortcut: KeyboardShortcut("k", modifiers: .command),
                accessibilityLabel: "Command palette"
            ) {
                openWindow(id: "main")
                NSApplication.shared.activate()
                inboxContext.appModel.isPaletteVisible = true
            },
            FooterItem(id: "terminal", title: "Terminal", tooltip: "Open a new terminal tab in Beth", accessibilityLabel: "New terminal") {
                openWindow(id: "main")
                NSApplication.shared.activate()
                opener.openNewTab()
            },
            FooterItem(id: "settings", title: "Settings", tooltip: "Open Beth's settings") {
                ActivationPolicy.bringToFront()
                openWindow(id: "main")
                opener.appModel.selection = .settings
            },
        ]
        if VoiceCoordinator.shared.isEnabled {
            items.append(
                FooterItem(
                    id: "voice", title: "Voice", systemImage: "mic", tooltip: "Start voice input. Click Done in the capsule when you finish.",
                    accessibilityLabel: "Start voice input"
                ) {
                    VoiceCoordinator.shared.toggleFromButton()
                })
        }
        let voiceControl = VoiceControlCoordinator.shared
        if voiceControl.canToggle {
            let isOn = voiceControl.mode.isOn
            items.append(
                FooterItem(
                    id: "voice-control", title: isOn ? "Stop listening" : "Voice Control", systemImage: isOn ? "mic.fill" : "waveform",
                    tooltip: AppShortcut.voiceControl.tooltip
                ) {
                    voiceControl.mode.toggle()
                })
        }
        items.append(
            FooterItem(id: "quit", title: "Quit", tooltip: "Quit Beth and stop its notifications") {
                NSApplication.shared.terminate(nil)
            })
        return items
    }

    private func footerButton(_ item: FooterItem) -> some View {
        Button(action: item.action) {
            footerLabel(item).frame(maxWidth: .infinity)
        }
        .keyboardShortcut(item.shortcut)
        .tooltip(item.tooltip)
        .accessibilityLabel(item.accessibilityLabel ?? item.title)
    }

    @ViewBuilder
    private func footerLabel(_ item: FooterItem) -> some View {
        if let systemImage = item.systemImage {
            Label(item.title, systemImage: systemImage)
        } else {
            Text(item.title)
        }
    }

    @ViewBuilder
    private func blockView(_ block: MenuBarBlock) -> some View {
        switch block {
        case .agentSummary:
            Label(store.summaryLine, systemImage: store.attentionCount > 0 ? "exclamationmark.circle.fill" : "checkmark.circle")
                .font(.headline)
        case .waiting: waitingSection
        case .inbox: MenuBarInboxLine(context: inboxContext)
        case .tasks: MenuBarTasksSection(coordinator: tasksCoordinator)
        case .nextMeeting: MenuBarNextMeeting(store: calendarCoordinator.store, coordinator: calendarCoordinator)
        case .today: MenuBarTodaySection(store: calendarCoordinator.store, coordinator: calendarCoordinator)
        case .timer: TMetricMenuBarLine(store: tmetricStore)
        case .slack: MenuBarSlackSection(coordinator: slackCoordinator)
        case .mcpWidgets: MenuBarMcpWidgets(context: inboxContext)
        }
    }

    private var waitingSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Waiting for you")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            let sessions = Array(store.attentionSessions.prefix(5))
            if sessions.isEmpty {
                Text("No agents are waiting for you.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(sessions) { snapshot in
                Button {
                    coordinator.activate(snapshot)
                } label: {
                    Label {
                        Text(snapshot.title).lineLimit(1)
                    } icon: {
                        AgentStatusIcon(status: snapshot.status)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct FooterItem: Identifiable {
    let id: String
    let title: String
    var systemImage: String?
    let tooltip: String
    var shortcut: KeyboardShortcut?
    var accessibilityLabel: String?
    let action: () -> Void
}

extension Array {
    fileprivate func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
