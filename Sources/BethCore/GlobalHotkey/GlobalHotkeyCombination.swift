import Foundation

public struct GlobalHotkeyCombination: Equatable, Hashable, Sendable {
    public static let commandMask: UInt32 = 256
    public static let shiftMask: UInt32 = 512
    public static let optionMask: UInt32 = 2048
    public static let controlMask: UInt32 = 4096
    public static let modifierMask: UInt32 = commandMask | shiftMask | optionMask | controlMask
    public static let requiredModifierMask: UInt32 = commandMask | optionMask | controlMask
    public static let escapeKeyCode: UInt32 = 53
    public static let highestKeyCode: UInt32 = 126

    private static let eventShiftFlag: UInt = 1 << 17
    private static let eventControlFlag: UInt = 1 << 18
    private static let eventOptionFlag: UInt = 1 << 19
    private static let eventCommandFlag: UInt = 1 << 20

    public let keyCode: UInt32
    public let modifiers: UInt32

    public init?(keyCode: UInt32, modifiers: UInt32) {
        let cleaned = modifiers & Self.modifierMask
        guard keyCode <= Self.highestKeyCode, cleaned & Self.requiredModifierMask != 0 else { return nil }
        self.keyCode = keyCode
        self.modifiers = cleaned
    }

    init(presetKeyCode: UInt32, modifiers: UInt32) {
        keyCode = presetKeyCode
        self.modifiers = modifiers
    }

    public static func modifiers(fromEventFlags flags: UInt) -> UInt32 {
        var result: UInt32 = 0
        if flags & eventCommandFlag != 0 { result |= commandMask }
        if flags & eventShiftFlag != 0 { result |= shiftMask }
        if flags & eventOptionFlag != 0 { result |= optionMask }
        if flags & eventControlFlag != 0 { result |= controlMask }
        return result
    }

    public var displayString: String {
        var text = ""
        if modifiers & Self.controlMask != 0 { text += "⌃" }
        if modifiers & Self.optionMask != 0 { text += "⌥" }
        if modifiers & Self.shiftMask != 0 { text += "⇧" }
        if modifiers & Self.commandMask != 0 { text += "⌘" }
        return text + GlobalHotkeyKeyNames.name(forKeyCode: keyCode)
    }

    public func isTaken(by systemShortcuts: [SystemShortcut]) -> Bool {
        systemShortcuts.contains { shortcut in
            shortcut.isEnabled && shortcut.keyCode == keyCode && shortcut.modifiers & Self.modifierMask == modifiers
        }
    }
}

public enum GlobalHotkeyRecordingResult: Equatable, Sendable {
    case accepted(GlobalHotkeyCombination)
    case cancelled
    case needsModifier
    case unsupportedKey

    public init(keyCode: UInt32, eventFlags: UInt) {
        let modifiers = GlobalHotkeyCombination.modifiers(fromEventFlags: eventFlags)
        let hasRequiredModifier = modifiers & GlobalHotkeyCombination.requiredModifierMask != 0
        if keyCode == GlobalHotkeyCombination.escapeKeyCode, !hasRequiredModifier {
            self = .cancelled
        } else if keyCode > GlobalHotkeyCombination.highestKeyCode {
            self = .unsupportedKey
        } else if let combination = GlobalHotkeyCombination(keyCode: keyCode, modifiers: modifiers) {
            self = .accepted(combination)
        } else {
            self = .needsModifier
        }
    }
}
