import Foundation
import Testing

@testable import BethCore

@MainActor
struct GitPreferencesStorageTests {
    private func suite() -> (UserDefaults, String) {
        let name = "GitPreferencesTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name) ?? .standard, name)
    }

    @Test func defaultsKeepTodaysBehaviour() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = GitPreferences(userDefaults: defaults)
        #expect(preferences.branchNameTemplate == BranchNameTemplate.defaultValue)
        #expect(preferences.effectiveBranchNameTemplate == BranchNameTemplate.defaultValue)
        #expect(preferences.branchNameTemplateProblem == nil)
        #expect(preferences.remoteOverrides.isEmpty)
    }

    @Test func theTemplateIsSavedAndReloaded() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        GitPreferences(userDefaults: defaults).branchNameTemplate = "{id}/{slug}"
        let reloaded = GitPreferences(userDefaults: defaults)
        #expect(reloaded.branchNameTemplate == "{id}/{slug}")
        #expect(reloaded.effectiveBranchNameTemplate == "{id}/{slug}")
        #expect(reloaded.branchNameExample == "abc-123/add-export")
        reloaded.resetBranchNameTemplate()
        #expect(GitPreferences(userDefaults: defaults).branchNameTemplate == BranchNameTemplate.defaultValue)
    }

    @Test func anInvalidTemplateShowsAProblemAndIsNotUsed() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = GitPreferences(userDefaults: defaults)
        preferences.branchNameTemplate = "{user}"
        #expect(preferences.branchNameTemplateProblem == .unknownPlaceholder("user"))
        #expect(preferences.effectiveBranchNameTemplate == BranchNameTemplate.defaultValue)
        #expect(preferences.branchNameExample == nil)
    }

    @Test func remoteOverridesAreSavedTrimmedAndRemovedWhenEmpty() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = GitPreferences(userDefaults: defaults)
        preferences.setRemoteOverride(GitRemoteOverride(remote: " upstream ", defaultBranch: ""), forRepository: "/Users/example/app")
        let reloaded = GitPreferences(userDefaults: defaults)
        #expect(reloaded.remoteOverride(forRepository: "/Users/example/app") == GitRemoteOverride(remote: "upstream", defaultBranch: nil))
        reloaded.setRemoteOverride(GitRemoteOverride(), forRepository: "/Users/example/app")
        #expect(GitPreferences(userDefaults: defaults).remoteOverrides.isEmpty)
    }
}
