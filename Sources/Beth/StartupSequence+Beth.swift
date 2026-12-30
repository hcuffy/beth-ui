import BethCore
import SwiftUI

extension BethApp {
    func startUp() async {
        applicationDelegate.confirmQuit = { [terminalStore] in terminalStore.confirmQuit() }
        AppRelaunch.confirmEndingPrograms = { [terminalStore] in terminalStore.confirmQuit() }
        applicationDelegate.shutdownServers = { [mcpStore, mcpWidgets, helperHost, connectorHost] in
            mcpWidgets.stop()
            helperHost.stop()
            await connectorHost.shutdown()
            await mcpStore.shutdownAll()
        }
        AppRelaunch.shutdown = applicationDelegate.shutdownServers
        wireMainWindowOpening()
        loadLocalData()
        guard await startup.run(startupSteps) else { return }
        applicationDelegate.startupFinished()
    }

    private func loadLocalData() {
        LegacyKeychainCleanup.removeNotionToken(secretStore: secretStore)
        customAccountsStore.load()
        tmetricStore.accountsDidLoad()
        inboxStore.load()
        localTasksStore.load()
        connectionStatus.refreshTokens()
    }

    private var startupSteps: [StartupStep] {
        systemSteps + serviceSteps + integrationSteps + workspaceSteps
    }

    private var systemSteps: [StartupStep] {
        [
            StartupStep(feature: .updates) { Self.startUpdates(updateStore, delegate: applicationDelegate) },
            StartupStep(feature: .voice) { VoiceCoordinator.shared.configure(settings: settings) },
            StartupStep(feature: .voiceControl) { VoiceControlCoordinator.shared.configure(settings: settings) },
            StartupStep(feature: .hotkey) { hotkeyHost.start(openMainWindow: openMainWindow) },
        ]
    }

    private var serviceSteps: [StartupStep] {
        [
            StartupStep(feature: .mcpWidgets) {
                mcpWidgets.start()
                NotificationService.shared.delegate.setMcpWidgetResponseHandler { [appModel, openMainWindow] _ in
                    appModel.selection = .inbox
                    openMainWindow()
                    ActivationPolicy.bringToFront()
                }
            },
            StartupStep(feature: .insights) {
                insightStore.load()
                insightSchedule.start()
            },
            StartupStep(feature: .helper) {
                let responder = AppHelperResponder(dependencies: helperDependencies)
                helperHost.start { request in await HelperDispatcher.handle(request, responder: responder) }
            },
            StartupStep(feature: .connector) {
                connectorHost.log.load()
                connectorHost.start(data: connectorData)
            },
        ]
    }

    private var integrationSteps: [StartupStep] {
        [
            StartupStep(feature: .sessions) { coordinator.start() },
            StartupStep(feature: .tasks) {
                tasksCoordinator.store.load()
                tasksCoordinator.start()
            },
            StartupStep(feature: .slack) {
                slackCoordinator.store.load()
                slackCoordinator.start()
            },
            StartupStep(feature: .tmetric) { tmetricStore.accountsDidLoad() },
            StartupStep(feature: .focus) { focusCoordinator.start() },
            StartupStep(feature: .vacation) { focusCoordinator.vacation.start() },
            StartupStep(feature: .calendar) { calendarCoordinator.start() },
        ]
    }

    private var workspaceSteps: [StartupStep] {
        [
            StartupStep(feature: .plugins) {
                await pluginsStore.refresh()
                pluginsStore.startWatching()
            },
            StartupStep(feature: .projects) {
                await projectsStore.refresh()
                projectsStore.startWatching()
            },
            StartupStep(feature: .mcpServers) { discoveryStore.offerFirstLaunchScanIfNeeded() },
        ]
    }
}
