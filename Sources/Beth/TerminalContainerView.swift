import AppKit
import BethCore
import SwiftUI

struct TerminalContainerView: NSViewRepresentable {
    let registry: TerminalViewRegistry
    let tab: TerminalTab?

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = TerminalTheme.background.cgColor
        return container
    }

    func updateNSView(_ container: NSView, context: Context) {
        guard let tab else {
            container.subviews.forEach { $0.removeFromSuperview() }
            return
        }
        let terminalView = registry.view(for: tab)
        guard terminalView.superview !== container else {
            return
        }
        container.subviews.forEach { $0.removeFromSuperview() }
        terminalView.frame = container.bounds
        terminalView.autoresizingMask = [.width, .height]
        container.addSubview(terminalView)
        DispatchQueue.main.async {
            container.window?.makeFirstResponder(terminalView)
        }
    }
}
