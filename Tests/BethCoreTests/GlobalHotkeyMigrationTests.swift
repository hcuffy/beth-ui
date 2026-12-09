import Foundation
import Testing

@testable import BethCore

@MainActor
struct GlobalHotkeyMigrationTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "beth-hotkey-migration-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func aSavedCommandShiftSpaceChoiceIsKept() throws {
        try withDefaults { defaults in
            defaults.set(true, forKey: "globalHotkeyEnabled")
            defaults.set("commandShiftSpace", forKey: "globalHotkeyChoice")
            let settings = GlobalHotkeySettings(userDefaults: defaults)
            #expect(settings.isEnabled)
            #expect(settings.combination == GlobalHotkeyChoice.commandShiftSpace.combination)
            #expect(defaults.object(forKey: "globalHotkeyKeyCode") as? Int == 49)
            #expect(defaults.object(forKey: "globalHotkeyModifiers") as? Int == 768)
        }
    }

    @Test func theOldChoiceKeyStaysReadable() throws {
        try withDefaults { defaults in
            defaults.set("commandShiftSpace", forKey: "globalHotkeyChoice")
            _ = GlobalHotkeySettings(userDefaults: defaults)
            #expect(defaults.string(forKey: "globalHotkeyChoice") == "commandShiftSpace")
        }
    }

    @Test func aRecordedCombinationWinsOverTheOldChoice() throws {
        try withDefaults { defaults in
            defaults.set("commandShiftSpace", forKey: "globalHotkeyChoice")
            let first = GlobalHotkeySettings(userDefaults: defaults)
            first.combination = GlobalHotkeyCombination(keyCode: 0, modifiers: GlobalHotkeyCombination.controlMask)
            let second = GlobalHotkeySettings(userDefaults: defaults)
            #expect(second.combination?.displayString == "⌃A")
            #expect(second.matchingPreset == nil)
        }
    }

    @Test func clearingSurvivesANewInstanceAndDoesNotMigrateAgain() throws {
        try withDefaults { defaults in
            defaults.set("commandShiftSpace", forKey: "globalHotkeyChoice")
            let first = GlobalHotkeySettings(userDefaults: defaults)
            first.combination = nil
            let second = GlobalHotkeySettings(userDefaults: defaults)
            #expect(second.combination == nil)
        }
    }

    @Test func recordingAfterClearingBringsTheHotkeyBack() throws {
        try withDefaults { defaults in
            let first = GlobalHotkeySettings(userDefaults: defaults)
            first.combination = nil
            first.combination = GlobalHotkeyChoice.optionSpace.combination
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
        }
    }

    @Test func corruptStoredValuesFallBackToTheOldChoice() throws {
        try withDefaults { defaults in
            defaults.set("commandShiftSpace", forKey: "globalHotkeyChoice")
            defaults.set(49, forKey: "globalHotkeyKeyCode")
            defaults.set(512, forKey: "globalHotkeyModifiers")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .commandShiftSpace)
        }
    }

    @Test func wrongTypedOrOutOfRangeValuesAreIgnored() throws {
        try withDefaults { defaults in
            defaults.set("forty", forKey: "globalHotkeyKeyCode")
            defaults.set(256, forKey: "globalHotkeyModifiers")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
            defaults.set(-4, forKey: "globalHotkeyKeyCode")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
            defaults.set(500, forKey: "globalHotkeyKeyCode")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
        }
    }

    @Test func aMissingModifierKeyFallsBackToTheOldChoice() throws {
        try withDefaults { defaults in
            defaults.set(49, forKey: "globalHotkeyKeyCode")
            #expect(GlobalHotkeySettings(userDefaults: defaults).matchingPreset == .optionSpace)
        }
    }

    @Test func aFreshUserGetsTheOldDefaultButStaysOff() throws {
        try withDefaults { defaults in
            let settings = GlobalHotkeySettings(userDefaults: defaults)
            #expect(settings.isEnabled == false)
            #expect(settings.matchingPreset == .optionSpace)
        }
    }
}
