import Testing

@testable import BethCore

struct GlobalHotkeyCombinationRecordingTests {
    private let command = GlobalHotkeyCombination.commandMask
    private let shift = GlobalHotkeyCombination.shiftMask
    private let option = GlobalHotkeyCombination.optionMask
    private let control = GlobalHotkeyCombination.controlMask

    @Test func shiftAloneIsNotEnough() {
        #expect(GlobalHotkeyCombination(keyCode: 49, modifiers: shift) == nil)
        #expect(GlobalHotkeyCombination(keyCode: 49, modifiers: 0) == nil)
    }

    @Test func commandOptionOrControlIsEnough() {
        #expect(GlobalHotkeyCombination(keyCode: 49, modifiers: command) != nil)
        #expect(GlobalHotkeyCombination(keyCode: 49, modifiers: option) != nil)
        #expect(GlobalHotkeyCombination(keyCode: 49, modifiers: control | shift) != nil)
    }

    @Test func outOfRangeKeyCodesAreRefused() {
        #expect(GlobalHotkeyCombination(keyCode: 127, modifiers: command) == nil)
        #expect(GlobalHotkeyCombination(keyCode: 126, modifiers: command) != nil)
    }

    @Test func unknownModifierBitsAreDropped() {
        let combination = GlobalHotkeyCombination(keyCode: 49, modifiers: command | 0x80000)
        #expect(combination?.modifiers == command)
    }

    @Test func displayStringUsesMacOrderAndKeyName() {
        #expect(GlobalHotkeyChoice.optionSpace.combination.displayString == "⌥Space")
        #expect(GlobalHotkeyChoice.commandShiftSpace.combination.displayString == "⇧⌘Space")
        let all = GlobalHotkeyCombination(keyCode: 0, modifiers: command | shift | option | control)
        #expect(all?.displayString == "⌃⌥⇧⌘A")
        #expect(GlobalHotkeyCombination(keyCode: 122, modifiers: control)?.displayString == "⌃F1")
        #expect(GlobalHotkeyCombination(keyCode: 123, modifiers: option)?.displayString == "⌥←")
    }

    @Test func eventFlagsConvertToCarbonModifiers() {
        let flags: UInt = (1 << 20) | (1 << 19) | (1 << 17) | (1 << 8)
        #expect(GlobalHotkeyCombination.modifiers(fromEventFlags: flags) == command | option | shift)
        #expect(GlobalHotkeyCombination.modifiers(fromEventFlags: 1 << 18) == control)
    }

    @Test func recordingAcceptsAKeyWithAModifier() {
        let result = GlobalHotkeyRecordingResult(keyCode: 49, eventFlags: 1 << 19)
        #expect(result == .accepted(GlobalHotkeyChoice.optionSpace.combination))
    }

    @Test func recordingRefusesPlainAndShiftOnlyKeys() {
        #expect(GlobalHotkeyRecordingResult(keyCode: 49, eventFlags: 0) == .needsModifier)
        #expect(GlobalHotkeyRecordingResult(keyCode: 0, eventFlags: 1 << 17) == .needsModifier)
    }

    @Test func escapeCancelsUnlessHeldWithAModifier() {
        #expect(GlobalHotkeyRecordingResult(keyCode: 53, eventFlags: 0) == .cancelled)
        #expect(GlobalHotkeyRecordingResult(keyCode: 53, eventFlags: 1 << 17) == .cancelled)
        #expect(GlobalHotkeyRecordingResult(keyCode: 53, eventFlags: 1 << 20) != .cancelled)
    }

    @Test func recordingRefusesUnknownKeyCodes() {
        #expect(GlobalHotkeyRecordingResult(keyCode: 200, eventFlags: 1 << 20) == .unsupportedKey)
    }

    @Test func anEnabledSystemShortcutTakesACustomCombination() throws {
        let combination = try #require(GlobalHotkeyCombination(keyCode: 0, modifiers: command | shift))
        let taken = SystemShortcut(keyCode: 0, modifiers: command | shift | 0x80000, isEnabled: true)
        let disabled = SystemShortcut(keyCode: 0, modifiers: command | shift, isEnabled: false)
        #expect(combination.isTaken(by: [taken]))
        #expect(combination.isTaken(by: [disabled]) == false)
    }
}
