import AppKit
import BethCore
import SwiftTerm

@MainActor
final class VoiceTextTarget {
    private weak var view: NSView?
    private weak var owner: AnyObject?
    private let isFieldEditor: Bool

    private init(view: NSView, owner: AnyObject?, isFieldEditor: Bool) {
        self.view = view
        self.owner = owner
        self.isFieldEditor = isFieldEditor
    }

    static func current() -> VoiceTextTarget? {
        guard NSApplication.shared.isActive, let responder = NSApplication.shared.keyWindow?.firstResponder as? NSView else { return nil }
        guard responder is NSTextInputClient else { return nil }
        if let textView = responder as? NSTextView {
            guard textView.isEditable else { return nil }
            return VoiceTextTarget(view: textView, owner: textView.delegate, isFieldEditor: textView.isFieldEditor)
        }
        return VoiceTextTarget(view: responder, owner: nil, isFieldEditor: false)
    }

    static func focus() -> VoiceTypingFocus {
        guard let responder = NSApplication.shared.keyWindow?.firstResponder as? NSView else { return .nothing }
        if sequence(first: responder, next: \.superview).contains(where: { $0 is TerminalView }) { return .terminal }
        guard let textView = responder as? NSTextView, textView.isEditable else { return .nothing }
        return textView.delegate is NSSecureTextField ? .secureField : .textField
    }

    func insert(_ text: String) -> Bool {
        guard let view, let window = view.window, window.firstResponder === view, let client = view as? NSTextInputClient else { return false }
        if isFieldEditor {
            guard let owner, let textView = view as? NSTextView, textView.delegate === owner else { return false }
        }
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        return true
    }
}
