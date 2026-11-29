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

@MainActor
final class VoiceCapsulePanel {
    var actions = VoiceCapsuleActions.none
    private var panel: NSPanel?
    private var hosting: NSHostingView<VoiceCapsuleView>?

    func show(session: VoiceSession) {
        let view = VoiceCapsuleView(session: session, actions: actions)
        if let hosting, let panel {
            hosting.rootView = view
            resize(panel, hosting)
            panel.orderFrontRegardless()
            return
        }
        let host = NSHostingView(rootView: view)
        let created = NSPanel(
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
        panel = created
        hosting = host
        resize(created, host)
        created.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func resize(_ panel: NSPanel, _ host: NSHostingView<VoiceCapsuleView>) {
        let size = host.fittingSize
        panel.setContentSize(NSSize(width: max(size.width, 320), height: size.height))
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.maxY - panel.frame.height - 16))
    }
}
