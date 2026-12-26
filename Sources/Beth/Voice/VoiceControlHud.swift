import AppKit
import BethCore
import SwiftUI

@MainActor
final class VoiceControlHud: NSObject, NSWindowDelegate {
    var onClose: (() -> Void)?
    private var panel: NSPanel?

    func show(mode: VoiceControlMode, confirmations: VoiceConfirmationController) {
        let panel = panel ?? makePanel(mode: mode, confirmations: confirmations)
        guard !panel.isVisible else { return }
        place(panel)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        onClose?()
        return false
    }

    private func makePanel(mode: VoiceControlMode, confirmations: VoiceConfirmationController) -> NSPanel {
        let view = VoiceControlHudView(mode: mode, confirmations: confirmations) { [weak self] in self?.onClose?() }
        let created = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 180), styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false)
        created.title = "Voice Control"
        created.contentView = NSHostingView(rootView: view)
        created.level = .floating
        created.hidesOnDeactivate = false
        created.canHide = false
        created.isReleasedWhenClosed = false
        created.becomesKeyOnlyIfNeeded = true
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        created.delegate = self
        panel = created
        return created
    }

    private func place(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 16, y: frame.minY + 16))
    }
}
