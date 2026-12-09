import Foundation
import Testing

@testable import BethCore

@MainActor
struct AgentPreferencesDefaultsTests {
    private func makeDefaults() -> UserDefaults {
        let name = "AgentPreferencesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaultsAreNeutral() {
        let preferences = AgentPreferences(userDefaults: makeDefaults())
        #expect(preferences.terminalChoice == .auto)
        #expect(preferences.editorChoice == .auto)
        #expect(preferences.watchesSessions)
        #expect(preferences.usesHerdr(isInstalled: true))
        #expect(!preferences.usesHerdr(isInstalled: false))
    }

    @Test func choicesAndSwitchesPersist() {
        let defaults = makeDefaults()
        let preferences = AgentPreferences(userDefaults: defaults)
        preferences.terminalChoice = .known("example.terminal")
        preferences.editorChoice = .custom("/Users/example/Apps/Editor.app")
        preferences.watchesSessions = false
        preferences.setUsesHerdr(false)
        let reloaded = AgentPreferences(userDefaults: defaults)
        #expect(reloaded.terminalChoice == .known("example.terminal"))
        #expect(reloaded.editorChoice == .custom("/Users/example/Apps/Editor.app"))
        #expect(!reloaded.watchesSessions)
        #expect(!reloaded.usesHerdr(isInstalled: true))
    }

    @Test func resettingToAutoClearsStoredValue() {
        let defaults = makeDefaults()
        let preferences = AgentPreferences(userDefaults: defaults)
        preferences.terminalChoice = .known("example.terminal")
        preferences.terminalChoice = .auto
        #expect(AgentPreferences(userDefaults: defaults).terminalChoice == .auto)
    }

    @Test func monitoringFollowsSwitches() {
        let preferences = AgentPreferences(userDefaults: makeDefaults())
        #expect(preferences.monitoring(isHerdrInstalled: true) == SessionMonitoring(watchesProcesses: true, usesHerdr: true))
        #expect(preferences.monitoring(isHerdrInstalled: false) == SessionMonitoring(watchesProcesses: true, usesHerdr: false))
        preferences.watchesSessions = false
        #expect(preferences.monitoring(isHerdrInstalled: true) == SessionMonitoring(watchesProcesses: false, usesHerdr: false))
    }
}
