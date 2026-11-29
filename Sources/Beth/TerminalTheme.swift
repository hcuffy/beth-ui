import AppKit
import SwiftTerm
import SwiftUI

enum TerminalTheme {
    static let backgroundHex: UInt32 = 0x121214
    static let foregroundHex: UInt32 = 0xD8D8DE
    static let stripHex: UInt32 = 0x1A1A1E
    static let fontSize: CGFloat = 12

    static let background = nsColor(backgroundHex)
    static let foreground = nsColor(foregroundHex)
    static let backgroundColor = Color(nsColor: background)
    static let stripColor = Color(nsColor: nsColor(stripHex))
    static let cursor = NSColor.systemBlue

    private static let paletteHex: [UInt32] = [
        0x2A2A30, 0xE5675F, 0x7BC47F, 0xE5C07B, 0x5C9DFF, 0xC678DD, 0x56B6C2, 0xC8C8D0,
        0x5A5A66, 0xFF8780, 0x9AE29E, 0xF2D693, 0x82B6FF, 0xD99BEA, 0x7FD0DA, 0xF2F2F6,
    ]

    static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    @MainActor
    static func apply(to view: LocalProcessTerminalView) {
        view.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        view.installColors(paletteHex.map(terminalColor))
        view.nativeBackgroundColor = background
        view.nativeForegroundColor = foreground
        view.caretColor = cursor
    }

    private static func terminalColor(_ hex: UInt32) -> SwiftTerm.Color {
        SwiftTerm.Color(
            red8: UInt16((hex >> 16) & 0xFF),
            green8: UInt16((hex >> 8) & 0xFF),
            blue8: UInt16(hex & 0xFF)
        )
    }
}
