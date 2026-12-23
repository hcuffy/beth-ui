import BethCore

@MainActor
enum McpWidgetsFactory {
    static func make(servers: McpServersStore, settings: AppSettings) -> McpWidgetsStore {
        var dependencies = McpWidgetsDependencies(notifyChange: { [weak settings] widget in
            guard settings?.notifyOnMcpWidgetChanges == true else { return }
            Task { await NotificationService.shared.postMcpWidgetChange(widget) }
        })
        dependencies.supervisor = AppLaunch.supervisor
        return McpWidgetsStore(servers: servers, dependencies: dependencies)
    }
}
