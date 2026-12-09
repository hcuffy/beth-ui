import Foundation

public enum TerminalAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case dark
    case light

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "Follow system"
        case .dark: "Dark"
        case .light: "Light"
        }
    }

    public func usesDark(systemIsDark: Bool) -> Bool {
        switch self {
        case .system: systemIsDark
        case .dark: true
        case .light: false
        }
    }
}

public struct TerminalPalette: Equatable, Sendable {
    public let isDark: Bool
    public let backgroundHex: UInt32
    public let foregroundHex: UInt32
    public let stripHex: UInt32
    public let ansiHex: [UInt32]

    public static let dark = TerminalPalette(
        isDark: true,
        backgroundHex: 0x121214,
        foregroundHex: 0xD8D8DE,
        stripHex: 0x1A1A1E,
        ansiHex: [
            0x2A2A30, 0xE5675F, 0x7BC47F, 0xE5C07B, 0x5C9DFF, 0xC678DD, 0x56B6C2, 0xC8C8D0,
            0x7C7C8C, 0xFF8780, 0x9AE29E, 0xF2D693, 0x82B6FF, 0xD99BEA, 0x7FD0DA, 0xF2F2F6,
        ]
    )

    public static let light = TerminalPalette(
        isDark: false,
        backgroundHex: 0xFAFAFC,
        foregroundHex: 0x1F2328,
        stripHex: 0xEDEDF0,
        ansiHex: [
            0x24292F, 0xC4352C, 0x1F7A3A, 0x8A6100, 0x1F5FD0, 0x9A3FB8, 0x0F7C8A, 0x4B4F58,
            0x6B7280, 0xB02A22, 0x16692F, 0x7A5400, 0x1A50B8, 0x8A33A6, 0x0B6B78, 0x2E3138,
        ]
    )
}

public struct TerminalStyle: Equatable, Sendable {
    public static let defaultFontSize: Double = 12
    public static let fontSizeRange: ClosedRange<Double> = 9...24

    public let palette: TerminalPalette
    public let fontSize: Double

    public init(appearance: TerminalAppearance, fontSize: Double, systemIsDark: Bool) {
        palette = appearance.usesDark(systemIsDark: systemIsDark) ? .dark : .light
        self.fontSize = Self.clamped(fontSize)
    }

    public static func clamped(_ fontSize: Double) -> Double {
        guard fontSize.isFinite else { return defaultFontSize }
        return min(max(fontSize.rounded(), fontSizeRange.lowerBound), fontSizeRange.upperBound)
    }
}
