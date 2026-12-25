import AppKit
import BethCore
import SwiftUI

struct VoiceCapsuleActions {
    var confirm: (VoiceConfirmation.Input) -> Void
    var cancelConfirmation: () -> Void
    var close: () -> Void
    var copy: () -> Void
    var finish: () -> Void
    var installModel: () -> Void
    var openSettings: (VoiceBlock) -> Void

    static var none: VoiceCapsuleActions {
        VoiceCapsuleActions(
            confirm: { _ in }, cancelConfirmation: {}, close: {}, copy: {}, finish: {}, installModel: {}, openSettings: { _ in })
    }
}

struct VoiceCapsuleContent {
    let session: VoiceSession
    let confirmations: VoiceConfirmationController
    let takesKeyFocus: Bool
}

final class CapsuleWindow: NSPanel {
    var acceptsKeyboard = false
    var onEscape: (() -> Void)?
    var onReturn: (() -> Void)?
    var onBecomeKey: (() -> Void)?

    override func becomeKey() {
        super.becomeKey()
        onBecomeKey?()
    }

    override var canBecomeKey: Bool { acceptsKeyboard }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override func keyDown(with event: NSEvent) {
        if Self.returnKeyCodes.contains(event.keyCode), let onReturn {
            if !event.isARepeat { onReturn() }
            return
        }
        guard event.keyCode == Self.escapeKeyCode, let onEscape else {
            super.keyDown(with: event)
            return
        }
        onEscape()
    }

    private static let escapeKeyCode: UInt16 = 53
    private static let returnKeyCodes: Set<UInt16> = [36, 76]
}

@MainActor
final class VoiceCapsulePanel {
    var actions = VoiceCapsuleActions.none
    var onEscape: (() -> Void)? {
        didSet { panel?.onEscape = onEscape }
    }
    var onBecomeKey: (() -> Void)? {
        didSet { panel?.onBecomeKey = onBecomeKey }
    }
    private var panel: CapsuleWindow?
    private var hosting: NSHostingView<VoiceCapsuleView>?

    func show(_ content: VoiceCapsuleContent) {
        let session = content.session
        let confirmations = content.confirmations
        let view = VoiceCapsuleView(session: session, confirmations: confirmations, actions: actions)
        let confirm = actions.confirm
        let onReturn: (() -> Void)? = confirmations.card == nil ? nil : { confirm(.returnKey) }
        if let hosting, let panel {
            hosting.rootView = view
            panel.onReturn = onReturn
            resize(panel, hosting)
            present(panel, for: content)
            return
        }
        let host = NSHostingView(rootView: view)
        let created = CapsuleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 80), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        created.contentView = host
        created.level = .floating
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.isMovableByWindowBackground = true
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        created.onEscape = onEscape
        created.onReturn = onReturn
        created.onBecomeKey = onBecomeKey
        panel = created
        hosting = host
        resize(created, host)
        present(created, for: content)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func present(_ panel: CapsuleWindow, for content: VoiceCapsuleContent) {
        panel.acceptsKeyboard = !content.session.phase.isBusy
        panel.orderFrontRegardless()
        if content.takesKeyFocus { panel.makeKey() }
    }

    private func resize(_ panel: NSPanel, _ host: NSHostingView<VoiceCapsuleView>) {
        let size = host.fittingSize
        panel.setContentSize(NSSize(width: max(size.width, 320), height: size.height))
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 16))
    }
}
