import AppKit
import BethCore
import SwiftUI

struct VoiceCapsuleActions {
    var close: () -> Void
    var copy: () -> Void
    var finish: () -> Void
    var installModel: () -> Void
    var openSettings: (VoiceBlock) -> Void

    static var none: VoiceCapsuleActions { VoiceCapsuleActions(close: {}, copy: {}, finish: {}, installModel: {}, openSettings: { _ in }) }
}

final class CapsuleWindow: NSPanel {
    var acceptsKeyboard = false
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { acceptsKeyboard }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

@MainActor
final class VoiceCapsulePanel {
    var actions = VoiceCapsuleActions.none
    var onEscape: (() -> Void)? {
        didSet { panel?.onEscape = onEscape }
    }
    private var panel: CapsuleWindow?
    private var escapeMonitor: Any?
    private var hosting: NSHostingView<VoiceCapsuleView>?

    func show(session: VoiceSession) {
        let view = VoiceCapsuleView(session: session, actions: actions)
        if let hosting, let panel {
            hosting.rootView = view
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
        panel = created
        hosting = host
        resize(created, host)
        present(created, for: session.phase)
    }

    func hide() {
        panel?.orderOut(nil)
        removeEscapeMonitor()
    }

    private func present(_ panel: CapsuleWindow, for phase: VoicePhase) {
        panel.acceptsKeyboard = !phase.isBusy
        panel.orderFrontRegardless()
        if panel.acceptsKeyboard { panel.makeKey() }
        installEscapeMonitor()
    }

    private func installEscapeMonitor() {
        guard escapeMonitor == nil else { return }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode, let onEscape = self?.onEscape else { return event }
            onEscape()
            return nil
        }
    }

    private func removeEscapeMonitor() {
        guard let escapeMonitor else { return }
        NSEvent.removeMonitor(escapeMonitor)
        self.escapeMonitor = nil
    }

    private static let escapeKeyCode: UInt16 = 53

    private func resize(_ panel: NSPanel, _ host: NSHostingView<VoiceCapsuleView>) {
        let size = host.fittingSize
        panel.setContentSize(NSSize(width: max(size.width, 320), height: size.height))
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 16))
    }
}
