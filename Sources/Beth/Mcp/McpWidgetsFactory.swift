import BethCore

@MainActor
enum McpWidgetsFactory {
    static func make(servers: McpServersStore, settings: AppSettings) -> McpWidgetsStore {
        McpWidgetsStore(
            servers: servers,
            dependencies: McpWidgetsDependencies(notifyChange: { [weak settings] widget in
                guard settings?.notifyOnMcpWidgetChanges == true else { return }
                Task { await NotificationService.shared.postMcpWidgetChange(widget) }
            }))
    }
}
