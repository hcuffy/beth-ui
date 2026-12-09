import Foundation
import Testing

@testable import BethCore

@MainActor
struct ModelSettingsMigrationTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "beth.test.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test func oldBuiltInDefaultsBecomeTheClaudeCodeDefault() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("claude-opus-5-5", forKey: "modelId.advisor")
        defaults.set("claude-sonnet-5-5", forKey: "modelId.worker")
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.modelId(for: .session) == nil)
        #expect(settings.modelId(for: .background) == nil)
        #expect(defaults.string(forKey: "modelId.advisor") == nil)
        #expect(defaults.string(forKey: "modelId.worker") == nil)
    }

    @Test func userChosenModelsAreKept() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("claude-haiku-5-5", forKey: "modelId.advisor")
        defaults.set("custom-model", forKey: "modelId.worker")
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.modelId(for: .session) == "claude-haiku-5-5")
        #expect(settings.modelId(for: .background) == "custom-model")
        #expect(AppSettings(userDefaults: defaults).modelId(for: .session) == "claude-haiku-5-5")
        #expect(defaults.string(forKey: "modelId.advisor") == nil)
    }

    @Test func removedRoleKeysAreDeleted() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("claude-haiku-5-5", forKey: "modelId.bulk")
        defaults.set("claude-fable-5-2", forKey: "modelId.escalation")
        let settings = AppSettings(userDefaults: defaults)
        #expect(defaults.string(forKey: "modelId.bulk") == nil)
        #expect(defaults.string(forKey: "modelId.escalation") == nil)
        #expect(settings.modelId(for: .session) == nil)
    }

    @Test func invalidStoredValueIsIgnored() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("--bad value", forKey: "modelId.advisor")
        defaults.set("x;y", forKey: "modelId.session")
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.modelId(for: .session) == nil)
    }

    @Test func settingNilClearsTheOverride() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.setModelId("custom-model", for: .session))
        #expect(settings.setModelId(nil, for: .session))
        #expect(settings.modelId(for: .session) == nil)
        #expect(AppSettings(userDefaults: defaults).modelId(for: .session) == nil)
    }
}
