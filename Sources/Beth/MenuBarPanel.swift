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

    private var store: SessionsStore { coordinator.sessionsStore }
    private var services: ConnectedServices { connectionStatus.services }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(MenuBarLayout.blocks(for: services), id: \.self) { block in
                blockView(block)
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 360)
        .onAppear {
            coordinator.openMainWindow = { openWindow(id: "main") }
            VoiceCoordinator.shared.openMainWindow = { openWindow(id: "main") }
            calendarCoordinator.store.refreshNow()
            tasksCoordinator.openMainWindow = { openWindow(id: "main") }
            tmetricStore.viewerAppeared()
            tasksCoordinator.store.viewerAppeared()
            slackCoordinator.openMainWindow = { openWindow(id: "main") }
            slackCoordinator.store.viewerAppeared()
        }
        .onDisappear {
            tmetricStore.viewerDisappeared()
            tasksCoordinator.store.viewerDisappeared()
            slackCoordinator.store.viewerDisappeared()
        }
    }

    private var footer: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                footerButton("Open Beth") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                }
                .keyboardShortcut(.defaultAction)
                footerButton("Palette") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                    inboxContext.appModel.isPaletteVisible = true
                }
                .keyboardShortcut("k", modifiers: .command)
                .help(AppShortcut.commandPalette.tooltip)
                footerButton("New terminal") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                    opener.openNewTab()
                }
            }
            GridRow {
                footerButton("Settings") {
                    ActivationPolicy.bringToFront()
                    openWindow(id: "main")
                    opener.appModel.selection = .settings
                }
                if VoiceCoordinator.shared.isEnabled {
                    voiceButton
                } else {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                }
                footerButton("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }

    private var voiceButton: some View {
        Button {
            VoiceCoordinator.shared.toggleFromButton()
        } label: {
            Image(systemName: "mic").frame(maxWidth: .infinity)
        }
        .help("Start voice input. Click Done in the capsule when you finish.")
        .accessibilityLabel("Start voice input")
    }

    private func footerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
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
