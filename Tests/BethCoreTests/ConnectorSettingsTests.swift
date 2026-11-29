import Foundation
import Testing

@testable import BethCore

@MainActor
struct ConnectorSettingsTests {
    private func makeDefaults() -> UserDefaults {
        let suite = "bt-connector-\(UUID().uuidString)"
        return UserDefaults(suiteName: suite) ?? .standard
    }

    @Test func defaultsAreOffWithReadToolsOnAndWriteToolsOff() {
        let settings = ConnectorSettings(userDefaults: makeDefaults())
        #expect(!settings.isEnabled)
        #expect(settings.port == 47821)
        #expect(settings.publicUrl.isEmpty)
        #expect(settings.todayDetail == .countsOnly)
        #expect(ConnectorTools.all.filter { !$0.isWrite }.allSatisfy { settings.isToolEnabled($0) })
        #expect(!settings.isToolEnabled(ConnectorTools.addTask))
    }

    @Test func valuesPersist() {
        let defaults = makeDefaults()
        let settings = ConnectorSettings(userDefaults: defaults)
        settings.isEnabled = true
        settings.port = 50000
        settings.publicUrl = "https://beth.example.com"
        settings.todayDetail = .withTitles
        settings.setTool(ConnectorTools.listToday, isEnabled: false)
        let reloaded = ConnectorSettings(userDefaults: defaults)
        #expect(reloaded.isEnabled)
        #expect(reloaded.port == 50000)
        #expect(reloaded.publicUrl == "https://beth.example.com")
        #expect(reloaded.todayDetail == .withTitles)
        #expect(!reloaded.isToolEnabled(ConnectorTools.listToday))
        #expect(reloaded.isToolEnabled(ConnectorTools.getAgentStatus))
    }

    @Test func invalidStoredPortFallsBackToTheDefault() {
        let defaults = makeDefaults()
        defaults.set(80, forKey: "connectorPort")
        #expect(ConnectorSettings(userDefaults: defaults).port == 47821)
    }

    @Test func portValidation() {
        #expect(ConnectorSettings.portMessage("47821") == nil)
        #expect(ConnectorSettings.portMessage("1024") == nil)
        #expect(ConnectorSettings.portMessage("65535") == nil)
        #expect(ConnectorSettings.portMessage("1023") != nil)
        #expect(ConnectorSettings.portMessage("65536") != nil)
        #expect(ConnectorSettings.portMessage("abc") != nil)
    }

    @Test func runtimeConfigFollowsToggleAndPublicUrl() {
        let settings = ConnectorSettings(userDefaults: makeDefaults())
        settings.publicUrl = "https://beth.example.com/"
        settings.setTool(ConnectorTools.getAgentStatus, isEnabled: false)
        let config = settings.runtimeConfig
        #expect(config.enabledTools == ["list_today"])
        #expect(config.allowedOrigins == ["https://beth.example.com"])
    }

    @Test func appSettingsOwnsTheConnectorSettings() {
        let defaults = makeDefaults()
        let app = AppSettings(userDefaults: defaults)
        app.connector.isEnabled = true
        #expect(AppSettings(userDefaults: defaults).connector.isEnabled)
    }
}
