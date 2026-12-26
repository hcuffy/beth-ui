import Foundation

public enum UndoShortcutFocus: Sendable {
    case textField
    case terminal
    case other
}

public enum UndoShortcutTarget: Sendable {
    case textUndo
    case nothing
    case triage
}

public enum UndoShortcutPolicy {
    public static func target(for focus: UndoShortcutFocus) -> UndoShortcutTarget {
        switch focus {
        case .textField: .textUndo
        case .terminal: .nothing
        case .other: .triage
        }
    }
}
