import Foundation

public enum GlobalHotkeyChoice: String, CaseIterable, Identifiable, Sendable {
    case optionSpace
    case commandShiftSpace

    public static let modifierMask: UInt32 = 256 | 512 | 2048 | 4096

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .optionSpace: "⌥ Space"
        case .commandShiftSpace: "⇧⌘ Space"
        }
    }

    public var keyCode: UInt32 { 49 }

    public var modifiers: UInt32 {
        switch self {
        case .optionSpace: 2048
        case .commandShiftSpace: 256 | 512
        }
    }

    public func isTaken(by systemShortcuts: [SystemShortcut]) -> Bool {
        systemShortcuts.contains { shortcut in
            shortcut.isEnabled && shortcut.keyCode == keyCode && shortcut.modifiers & Self.modifierMask == modifiers
        }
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
