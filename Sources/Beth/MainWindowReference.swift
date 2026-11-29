import AppKit
import SwiftUI

@MainActor
enum MainWindowReference {
    static weak var window: NSWindow?
}

struct MainWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> ReaderView { ReaderView() }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { MainWindowReference.window = window }
        }
    }
}
