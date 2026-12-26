import AppKit
import BethCore
import SwiftTerm
import SwiftUI

struct InboxUndoBar: View {
    let context: InboxContext

    var body: some View {
        VStack(spacing: 0) {
            if let title = context.lastAction.barTitle {
                bar(title)
            }
        }
        .background(shortcut)
    }

    private func bar(_ title: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: context.lastAction.problem ?? title)
                .lineLimit(2)
            Text(verbatim: "·")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Button("Undo") { context.undoTriage() }
                .buttonStyle(.link)
                .tooltip("Undo the last Done or Snooze (⌘Z)")
            Spacer()
            Button {
                context.lastAction.dismissBar()
            } label: {
                Label("Dismiss", systemImage: "xmark")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
        }
        .font(.callout)
        .padding(8)
    }

    private var shortcut: some View {
        Button("Undo triage", action: undoFromKeyboard)
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!context.lastAction.canUndoTriage)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private func undoFromKeyboard() {
        switch UndoShortcutPolicy.target(for: focus) {
        case .textUndo: NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
        case .nothing: break
        case .triage: context.undoTriage()
        }
    }

    private var focus: UndoShortcutFocus {
        let responder = NSApp.keyWindow?.firstResponder
        if responder is TerminalView { return .terminal }
        return responder is NSText ? .textField : .other
    }
}
