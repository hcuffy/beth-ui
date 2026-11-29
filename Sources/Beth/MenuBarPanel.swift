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
            HStack {
                Button("Open Beth") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                }
                .keyboardShortcut(.defaultAction)
                Button("Palette") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                    inboxContext.appModel.isPaletteVisible = true
                }
                .keyboardShortcut("k", modifiers: .command)
                .help(AppShortcut.commandPalette.tooltip)
                if VoiceCoordinator.shared.isEnabled {
                    Button {
                        VoiceCoordinator.shared.toggleFromButton()
                    } label: {
                        Image(systemName: "mic")
                    }
                    .help("Start voice input. Click Done in the capsule when you finish.")
                    .accessibilityLabel("Start voice input")
                }
                Button("New terminal") {
                    openWindow(id: "main")
                    NSApplication.shared.activate()
                    opener.openNewTab()
                }
                Spacer()
                Button("Settings") {
                    ActivationPolicy.bringToFront()
                    openWindow(id: "main")
                    opener.appModel.selection = .settings
                }
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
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
