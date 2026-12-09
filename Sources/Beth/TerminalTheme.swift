import AppKit
import BethCore
import SwiftTerm
import SwiftUI

struct TerminalTheme {
    let style: TerminalStyle

    var palette: TerminalPalette { style.palette }
    var background: NSColor { Self.nsColor(palette.backgroundHex) }
    var foreground: NSColor { Self.nsColor(palette.foregroundHex) }
    var backgroundColor: SwiftUI.Color { SwiftUI.Color(nsColor: background) }
    var stripColor: SwiftUI.Color { SwiftUI.Color(nsColor: Self.nsColor(palette.stripHex)) }
    var colorScheme: ColorScheme { palette.isDark ? .dark : .light }

    static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    @MainActor
    func apply(to view: LocalProcessTerminalView, replacing previous: TerminalTheme?) {
        if previous?.style.fontSize != style.fontSize {
            view.font = NSFont.monospacedSystemFont(ofSize: CGFloat(style.fontSize), weight: .regular)
        }
        guard previous?.palette != palette else { return }
        view.installColors(palette.ansiHex.map(Self.terminalColor))
        view.nativeBackgroundColor = background
        view.nativeForegroundColor = foreground
        view.caretColor = NSColor.systemBlue
    }

    private static func terminalColor(_ hex: UInt32) -> SwiftTerm.Color {
        SwiftTerm.Color(
            red8: UInt16((hex >> 16) & 0xFF),
            green8: UInt16((hex >> 8) & 0xFF),
            blue8: UInt16(hex & 0xFF)
        )
    }
}
