import Foundation
import Testing

@testable import BethCore

struct TerminalPaletteContrastTests {
    private static let readableRatio = 4.5

    @Test func contrastOfBlackAndWhiteIsTwentyOne() {
        #expect(abs(ColorContrast.ratio(0x000000, 0xFFFFFF) - 21) < 0.001)
        #expect(ColorContrast.ratio(0x123456, 0x123456) == 1)
    }

    @Test func darkPaletteIsReadableOnItsBackground() {
        let palette = TerminalPalette.dark
        #expect(ColorContrast.ratio(palette.foregroundHex, palette.backgroundHex) >= 7)
        for (index, color) in palette.ansiHex.enumerated() where index != 0 {
            #expect(ColorContrast.ratio(color, palette.backgroundHex) >= Self.readableRatio, "dark colour \(index)")
        }
    }

    @Test func lightPaletteIsReadableOnItsBackground() {
        let palette = TerminalPalette.light
        #expect(ColorContrast.ratio(palette.foregroundHex, palette.backgroundHex) >= 7)
        for (index, color) in palette.ansiHex.enumerated() {
            #expect(ColorContrast.ratio(color, palette.backgroundHex) >= Self.readableRatio, "light colour \(index)")
        }
    }

    @Test func bothPalettesHaveSixteenColours() {
        #expect(TerminalPalette.dark.ansiHex.count == 16)
        #expect(TerminalPalette.light.ansiHex.count == 16)
    }

    @Test func followSystemPicksThePaletteOfTheSystem() {
        #expect(TerminalStyle(appearance: .system, fontSize: 12, systemIsDark: true).palette == .dark)
        #expect(TerminalStyle(appearance: .system, fontSize: 12, systemIsDark: false).palette == .light)
    }

    @Test func explicitAppearanceIgnoresTheSystem() {
        #expect(TerminalStyle(appearance: .dark, fontSize: 12, systemIsDark: false).palette == .dark)
        #expect(TerminalStyle(appearance: .light, fontSize: 12, systemIsDark: true).palette == .light)
    }

    @Test func fontSizeIsClampedToTheSupportedRange() {
        #expect(TerminalStyle.clamped(2) == 9)
        #expect(TerminalStyle.clamped(99) == 24)
        #expect(TerminalStyle.clamped(13.4) == 13)
        #expect(TerminalStyle.clamped(.nan) == 12)
        #expect(TerminalStyle.defaultFontSize == 12)
    }
}
