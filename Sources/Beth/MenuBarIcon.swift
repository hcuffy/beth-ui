import AppKit
import BethCore
import SwiftUI

enum MenuBarIcon {
    static let size = NSSize(width: 18, height: 18)

    static func image(severity: MenuBarSeverity, isHighContrast: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            draw(severity: severity, isHighContrast: isHighContrast, in: rect)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = severity.accessibilityLabel
        return image
    }

    static func fillColor(level: SeverityLevel, intensity: Double, isHighContrast: Bool) -> NSColor {
        let hue: Double =
            switch level {
            case .green: 0.36
            case .yellow: 0.14
            case .orange: 0.07
            case .red: 0.0
            }
        let saturation = isHighContrast ? 1.0 : 0.3 + 0.7 * intensity
        let brightness = isHighContrast ? 0.95 : 0.72 + 0.28 * intensity
        return NSColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
    }

    private static let blueColor = NSColor(srgbRed: 0.04, green: 0.52, blue: 1, alpha: 1)
    private static let amberColor = NSColor(srgbRed: 1, green: 0.62, blue: 0.04, alpha: 1)
    private static let greenColor = NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1)

    private static func draw(severity: MenuBarSeverity, isHighContrast: Bool, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let center = CGPoint(x: rect.midX, y: rect.midY - 0.8)
        let lineWidth: CGFloat = isHighContrast ? 1.8 : 1.5
        let arcs: [(radius: CGFloat, middleAngle: CGFloat, color: NSColor)] = [
            (6.6, 180, amberColor), (6.6, 0, greenColor),
        ]
        for arc in arcs {
            let path = CGMutablePath()
            path.addArc(
                center: center, radius: arc.radius, startAngle: radians(arc.middleAngle - 42), endAngle: radians(arc.middleAngle + 42),
                clockwise: false)
            stroke(path, in: context, style: (arc.color.cgColor, lineWidth))
        }
        drawSweep(in: context, center: center, lineWidth: lineWidth)
        drawCore(in: context, center: center, color: fillColor(level: severity.level, intensity: severity.intensity, isHighContrast: isHighContrast))
    }

    private static func radians(_ degrees: CGFloat) -> CGFloat { degrees * .pi / 180 }

    private static func stroke(_ path: CGPath, in context: CGContext, style: (color: CGColor, width: CGFloat)) {
        context.saveGState()
        context.addPath(path)
        context.setStrokeColor(style.color)
        context.setLineWidth(style.width)
        context.setLineCap(.round)
        context.strokePath()
        context.restoreGState()
    }

    private static func drawSweep(in context: CGContext, center: CGPoint, lineWidth: CGFloat) {
        let sweep = CGMutablePath()
        sweep.addArc(center: center, radius: 8.6, startAngle: radians(140), endAngle: radians(40), clockwise: true)
        let outline = sweep.copy(strokingWithWidth: lineWidth + 0.3, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let colors = [blueColor.cgColor, amberColor.cgColor, greenColor.cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.55, 1])
        else { return }
        context.saveGState()
        context.addPath(outline)
        context.clip()
        context.drawLinearGradient(
            gradient, start: CGPoint(x: center.x - 8.6, y: center.y), end: CGPoint(x: center.x + 8.6, y: center.y),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func drawCore(in context: CGContext, center: CGPoint, color: NSColor) {
        let glowColors = [color.withAlphaComponent(0.85).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        if let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: glowColors, locations: [0.6, 1]) {
            context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 5.0, options: [])
        }
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: CGRect(x: center.x - 3.4, y: center.y - 3.4, width: 6.8, height: 6.8))
        context.setFillColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        context.fillEllipse(in: CGRect(x: center.x - 1.7, y: center.y + 0.3, width: 1.6, height: 1.6))
    }
}

struct MenuBarLabel: View {
    let severity: MenuBarSeverity
    let inboxContext: InboxContext
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let count = inboxContext.countedEntries.count
        let severity = inboxContext.tasks.settings.alerts.isShown(.agents) ? severity : MenuBarSeverity(counts: [:])
        return HStack(spacing: 4) {
            Image(nsImage: MenuBarIcon.image(severity: severity, isHighContrast: contrast == .increased))
                .renderingMode(.original)
            if let badge = MenuBarBadge.text(count: count) {
                Text(badge)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([severity.accessibilityLabel, MenuBarBadge.accessibilityLabel(count: count)].compactMap { $0 }.joined(separator: ", "))
    }
}
