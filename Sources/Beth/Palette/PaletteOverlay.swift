import AppKit
import SwiftUI

@MainActor
final class PaletteFocusMemory {
    private weak var window: NSWindow?
    private weak var responder: NSResponder?

    func remember() {
        window = NSApplication.shared.keyWindow
        responder = window?.firstResponder
    }

    func restore() {
        Task { @MainActor [weak self] in
            guard let window = self?.window, let responder = self?.responder else { return }
            window.makeFirstResponder(responder)
        }
    }
}

struct PaletteOverlay: View {
    let context: PaletteContext
    let close: @MainActor (_ afterwards: (@MainActor () -> Void)?) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { close(nil) }
                .accessibilityHidden(true)
            PaletteView(context: context, dismiss: close)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
                .shadow(radius: 20)
                .padding(.top, 80)
                .accessibilityAddTraits(.isModal)
        }
    }
}
