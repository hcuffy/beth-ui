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

final class CapsuleWindow: NSPanel {
    var acceptsKeyboard = false
    var onEscape: (() -> Void)?
    var onReturn: (() -> Void)?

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
    private var panel: CapsuleWindow?
    private var hosting: NSHostingView<VoiceCapsuleView>?

    func show(session: VoiceSession, confirmations: VoiceConfirmationController) {
        let view = VoiceCapsuleView(session: session, confirmations: confirmations, actions: actions)
        let confirm = actions.confirm
        let onReturn: (() -> Void)? = confirmations.card == nil ? nil : { confirm(.returnKey) }
        if let hosting, let panel {
            hosting.rootView = view
            panel.onReturn = onReturn
            resize(panel, hosting)
            present(panel, for: session.phase)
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
        panel = created
        hosting = host
        resize(created, host)
        present(created, for: session.phase)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func present(_ panel: CapsuleWindow, for phase: VoicePhase) {
        panel.acceptsKeyboard = !phase.isBusy
        panel.orderFrontRegardless()
        if panel.acceptsKeyboard { panel.makeKey() }
    }

    private func resize(_ panel: NSPanel, _ host: NSHostingView<VoiceCapsuleView>) {
        let size = host.fittingSize
        panel.setContentSize(NSSize(width: max(size.width, 320), height: size.height))
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 16))
    }
}
