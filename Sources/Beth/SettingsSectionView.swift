import BethCore
import SwiftUI

struct SettingsServices {
    let settings: AppSettings
    let projectsStore: ProjectsStore
    let secretStore: any SecretStore
    let customAccountsStore: CustomAccountsStore
    let tmetricStore: TMetricStore
    let discoveryStore: McpDiscoveryStore
    let coordinator: AgentCoordinator
    let calendarCoordinator: CalendarCoordinator
    let connectorHost: ConnectorHost
    let hotkeyHost: GlobalHotkeyHost
    let insightStore: InsightStore
    let focusCoordinator: FocusCoordinator
    let updateStore: UpdateStore
    let tokenRefresher: TokenRefresher
    let connectionStatus: ConnectionStatus
    let mcpWidgets: McpWidgetsStore
}

struct SettingsTabListView: View {
    @Bindable var appModel: AppModel

    var body: some View {
        List(SettingsTab.allCases, selection: $appModel.settingsTab) { tab in
            Label(tab.title, systemImage: tab.symbolName)
                .tag(tab)
        }
        .navigationTitle("Settings")
    }
}

struct SettingsDetailView: View {
    let services: SettingsServices
    let tab: SettingsTab

    var body: some View {
        content
            .navigationTitle(tab.title)
            .id(tab)
    }

    private var featureSetupFacts: FeatureSetupFacts {
        var facts = FeatureSetupFacts(services: services.connectionStatus.services)
        facts.isConnectorEnabled = services.connectorHost.settings.isEnabled
        facts.isVoiceEnabled = services.settings.voiceEnabled
        facts.isVoiceControlOn = VoiceControlCoordinator.shared.mode.isOn
        facts.isFocusActive = services.focusCoordinator.store.isActive
        facts.isVacationActive = services.focusCoordinator.vacation.store.isActive
        facts.hasPinnedWidgets = !services.mcpWidgets.widgets.isEmpty
        return facts
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .general:
            GeneralSettingsView(settings: services.settings, hotkeyHost: services.hotkeyHost, updateStore: services.updateStore)
        case .workspace:
            WorkspaceSettingsView(settings: services.settings, projectsStore: services.projectsStore)
        case .notifications:
            NotificationsSettingsView(settings: services.settings, focusCoordinator: services.focusCoordinator)
        case .accounts:
            AccountsSettingsView(
                settings: services.settings, secretStore: services.secretStore, customAccountsStore: services.customAccountsStore,
                tmetricStore: services.tmetricStore, discoveryStore: services.discoveryStore,
                tokenRefresher: services.tokenRefresher)
        case .tasks:
            TasksSettingsView(settings: services.settings, projectsStore: services.projectsStore)
        case .agents:
            AgentsSettingsView(
                settings: services.settings, sessionsStore: services.coordinator.sessionsStore, hooksManager: services.coordinator.hooksManager)
        case .models:
            ModelsSettingsView(settings: services.settings)
        case .calendar:
            CalendarSettingsView(
                settings: services.settings, store: services.calendarCoordinator.store, coordinator: services.calendarCoordinator)
        case .voice:
            VoiceSettingsView(settings: services.settings)
        case .remoteConnector:
            RemoteConnectorSettingsView(host: services.connectorHost)
        case .insights:
            InsightsSettingsView(
                settings: services.settings.insights, store: services.insightStore, projectsFolderPath: services.settings.projectsFolderPath)
        case .diagnostics:
            DiagnosticsSettingsView(facts: featureSetupFacts)
        }
    }
}
