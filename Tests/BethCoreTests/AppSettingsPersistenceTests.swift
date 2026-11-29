import Foundation
import Testing

@testable import BethCore

@MainActor
struct AppSettingsPersistenceTests {
    private func makeUserDefaults(name: String) throws -> UserDefaults {
        let suiteName = "io.github.hcuffy.beth.tests.\(name)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        return userDefaults
    }

    private func removeUserDefaults(name: String) {
        UserDefaults().removePersistentDomain(forName: "io.github.hcuffy.beth.tests.\(name)")
    }

    @Test func defaults() throws {
        let name = "defaults"
        defer { removeUserDefaults(name: name) }
        let settings = AppSettings(userDefaults: try makeUserDefaults(name: name))
        #expect(settings.projectsFolderPath == AppSettings.defaultProjectsFolderPath)
        #expect(!settings.projectsFolderPath.hasPrefix("~"))
        #expect(settings.gitlabBaseUrl == "https://gitlab.com")
        #expect(settings.githubBaseUrl == "https://github.com")
        #expect(settings.showDockIcon == false)
        #expect(settings.notifyWhenAgentNeedsMe)
        #expect(settings.voiceReleaseAction == .runCommands)
        for role in ModelRole.allCases {
            #expect(settings.modelId(for: role) == role.defaultModelId)
        }
    }

    @Test func valuesPersistAcrossInstances() throws {
        let name = "persistence"
        defer { removeUserDefaults(name: name) }
        let userDefaults = try makeUserDefaults(name: name)
        let settings = AppSettings(userDefaults: userDefaults)
        settings.projectsFolderPath = "/tmp/example"
        settings.gitlabBaseUrl = "https://git.example.org"
        settings.githubBaseUrl = "https://github.example.org"
        settings.showDockIcon = true
        settings.dismissedTaskSourceHints = ["github"]
        settings.setModelId("custom-model", for: .worker)
        settings.voiceReleaseAction = .dictateOnly

        let reloaded = AppSettings(userDefaults: userDefaults)
        #expect(reloaded.projectsFolderPath == "/tmp/example")
        #expect(reloaded.gitlabBaseUrl == "https://git.example.org")
        #expect(reloaded.githubBaseUrl == "https://github.example.org")
        #expect(reloaded.showDockIcon)
        #expect(reloaded.dismissedTaskSourceHints == ["github"])
        #expect(reloaded.voiceReleaseAction == .dictateOnly)
        #expect(reloaded.modelId(for: .worker) == "custom-model")
        #expect(reloaded.modelId(for: .advisor) == ModelRole.advisor.defaultModelId)
    }

    @Test func resetRestoresModelDefaults() throws {
        let name = "reset"
        defer { removeUserDefaults(name: name) }
        let userDefaults = try makeUserDefaults(name: name)
        let settings = AppSettings(userDefaults: userDefaults)
        settings.setModelId("custom-model", for: .bulk)
        settings.resetModelIds()
        #expect(settings.modelId(for: .bulk) == ModelRole.bulk.defaultModelId)
        #expect(AppSettings(userDefaults: userDefaults).modelId(for: .bulk) == ModelRole.bulk.defaultModelId)
    }
}
