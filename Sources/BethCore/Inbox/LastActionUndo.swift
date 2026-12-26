import Foundation
import Observation

public struct UndoableAction {
    public var label: String?
    public var selectedId: String?
    public var revert: InboxUndo

    public init(label: String? = nil, selectedId: String? = nil, revert: @escaping InboxUndo) {
        self.label = label
        self.selectedId = selectedId
        self.revert = revert
    }
}

public struct UndoResult: Equatable, Sendable {
    public var selectedId: String?
    public var problem: String?
}

@MainActor
@Observable
public final class LastActionUndo {
    public private(set) var problem: String?
    private var latest: UndoableAction?
    private var isBarDismissed = false

    public init() {}

    public var canUndo: Bool { latest != nil }

    public var canUndoTriage: Bool { latest?.label != nil }

    public var barTitle: String? { isBarDismissed ? nil : latest?.label }

    public func remember(_ action: UndoableAction) {
        latest = action
        problem = nil
        isBarDismissed = false
    }

    public func undo() -> UndoResult? {
        guard let action = latest else { return nil }
        latest = nil
        problem = nil
        guard let failure = action.revert() else { return UndoResult(selectedId: action.selectedId) }
        if latest == nil { latest = action }
        problem = failure
        isBarDismissed = false
        return UndoResult(problem: failure)
    }

    public func undoTriage() -> UndoResult? {
        canUndoTriage ? undo() : nil
    }

    public func dismissBar() {
        isBarDismissed = true
    }

    public func clear() {
        latest = nil
        problem = nil
    }
}
