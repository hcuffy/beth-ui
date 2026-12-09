import Foundation

public enum GlobalHotkeyChoice: String, CaseIterable, Identifiable, Sendable {
    case optionSpace
    case commandShiftSpace

    public var id: String { rawValue }

    public var title: String { combination.displayString }

    public var combination: GlobalHotkeyCombination {
        switch self {
        case .optionSpace:
            GlobalHotkeyCombination(presetKeyCode: 49, modifiers: GlobalHotkeyCombination.optionMask)
        case .commandShiftSpace:
            GlobalHotkeyCombination(presetKeyCode: 49, modifiers: GlobalHotkeyCombination.commandMask | GlobalHotkeyCombination.shiftMask)
        }
    }

    public func isTaken(by systemShortcuts: [SystemShortcut]) -> Bool {
        combination.isTaken(by: systemShortcuts)
    }
}

public struct SystemShortcut: Equatable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var isEnabled: Bool

    public init(keyCode: UInt32, modifiers: UInt32, isEnabled: Bool) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.isEnabled = isEnabled
    }
}

public enum GlobalHotkeyState: Equatable, Sendable {
    case off
    case registered
    case taken
}
