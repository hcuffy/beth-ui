import Foundation
import Testing

@testable import BethCore

@MainActor
struct GlobalHotkeySettingsStorageTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "beth-hotkey-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func isOffByDefaultAndUsesOptionSpace() throws {
        try withDefaults { defaults in
            let settings = GlobalHotkeySettings(userDefaults: defaults)
            #expect(settings.isEnabled == false)
            #expect(settings.combination == GlobalHotkeyChoice.optionSpace.combination)
            #expect(settings.matchingPreset == .optionSpace)
        }
    }

    @Test func valuesSurviveANewInstance() throws {
        try withDefaults { defaults in
            let first = GlobalHotkeySettings(userDefaults: defaults)
            first.isEnabled = true
            first.combination = GlobalHotkeyChoice.commandShiftSpace.combination
            let second = GlobalHotkeySettings(userDefaults: defaults)
            #expect(second.isEnabled)
            #expect(second.matchingPreset == .commandShiftSpace)
        }
    }

    @Test func anUnknownOrRemovedStoredChoiceFallsBackToOptionSpace() throws {
        try withDefaults { defaults in
            defaults.set("controlOptionSpace", forKey: "globalHotkeyChoice")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
        }
    }

    @Test func everyChoiceUsesTheSpaceKeyWithDistinctModifiers() {
        #expect(Set(GlobalHotkeyChoice.allCases.map(\.combination.keyCode)) == [49])
        #expect(Set(GlobalHotkeyChoice.allCases.map(\.combination.modifiers)).count == GlobalHotkeyChoice.allCases.count)
    }

    @Test func anEnabledSystemShortcutWithTheSameKeysTakesTheChoice() {
        let spotlight = SystemShortcut(keyCode: 49, modifiers: 256, isEnabled: true)
        let optionSpace = SystemShortcut(keyCode: 49, modifiers: 2048 | 0x80000, isEnabled: true)
        let disabled = SystemShortcut(keyCode: 49, modifiers: 256 | 512, isEnabled: false)
        #expect(GlobalHotkeyChoice.optionSpace.isTaken(by: [spotlight, optionSpace]))
        #expect(GlobalHotkeyChoice.commandShiftSpace.isTaken(by: [spotlight, disabled]) == false)
        #expect(GlobalHotkeyChoice.optionSpace.isTaken(by: []) == false)
    }
}
