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
        image.isTemplate = severity.level == .green
        image.accessibilityDescription = severity.accessibilityLabel
        return image
    }

    static func addingMicrophone(to icon: NSImage) -> NSImage {
        let isTemplate = icon.isTemplate
        let image = NSImage(size: NSSize(width: size.width + 14, height: size.height), flipped: false) { _ in
            icon.draw(in: NSRect(origin: .zero, size: size))
            let color: NSColor = isTemplate ? .black : .systemRed
            let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold).applying(.init(paletteColors: [color]))
            let symbol = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
            guard let symbol else { return false }
            symbol.draw(at: NSPoint(x: size.width + 3, y: (size.height - symbol.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = isTemplate
        image.accessibilityDescription = icon.accessibilityDescription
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
        let isTemplate = severity.level == .green
        let center = CGPoint(x: rect.midX, y: rect.midY - 0.8)
        let lineWidth: CGFloat = isHighContrast ? 1.8 : 1.5
        let arcs: [(radius: CGFloat, middleAngle: CGFloat, color: NSColor)] = [
            (6.6, 180, isTemplate ? .black : amberColor), (6.6, 0, isTemplate ? .black : greenColor),
        ]
        for arc in arcs {
            let path = CGMutablePath()
            path.addArc(
                center: center, radius: arc.radius, startAngle: radians(arc.middleAngle - 42), endAngle: radians(arc.middleAngle + 42),
                clockwise: false)
            stroke(path, in: context, style: (arc.color.cgColor, lineWidth))
        }
        drawSweep(in: context, center: center, style: (lineWidth, isTemplate))
        let color = isTemplate ? NSColor.black : fillColor(level: severity.level, intensity: severity.intensity, isHighContrast: isHighContrast)
        drawCore(in: context, center: center, style: (severity.level, color, isTemplate))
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

    private static func drawSweep(in context: CGContext, center: CGPoint, style: (lineWidth: CGFloat, isTemplate: Bool)) {
        let sweep = CGMutablePath()
        sweep.addArc(center: center, radius: 8.6, startAngle: radians(140), endAngle: radians(40), clockwise: true)
        let outline = sweep.copy(strokingWithWidth: style.lineWidth + 0.3, lineCap: .round, lineJoin: .round, miterLimit: 10)
        context.saveGState()
        context.addPath(outline)
        if style.isTemplate {
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            context.restoreGState()
            return
        }
        let colors = [blueColor.cgColor, amberColor.cgColor, greenColor.cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.55, 1])
        else {
            context.restoreGState()
            return
        }
        context.clip()
        context.drawLinearGradient(
            gradient, start: CGPoint(x: center.x - 8.6, y: center.y), end: CGPoint(x: center.x + 8.6, y: center.y),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func drawCore(in context: CGContext, center: CGPoint, style: (level: SeverityLevel, color: NSColor, isTemplate: Bool)) {
        if !style.isTemplate {
            let glowColors = [style.color.withAlphaComponent(0.85).cgColor, style.color.withAlphaComponent(0).cgColor] as CFArray
            if let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: glowColors, locations: [0.6, 1]) {
                context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 5.0, options: [])
            }
        }
        context.setFillColor(style.color.cgColor)
        context.addPath(coreShape(for: style.level, center: center))
        context.fillPath()
        drawCoreMark(in: context, center: center, style: (style.level, style.isTemplate))
    }

    private static func coreShape(for level: SeverityLevel, center: CGPoint) -> CGPath {
        let path = CGMutablePath()
        switch level {
        case .green, .yellow:
            path.addEllipse(in: CGRect(x: center.x - 3.4, y: center.y - 3.4, width: 6.8, height: 6.8))
        case .orange:
            path.move(to: CGPoint(x: center.x, y: center.y + 4.4))
            path.addLine(to: CGPoint(x: center.x + 4.4, y: center.y))
            path.addLine(to: CGPoint(x: center.x, y: center.y - 4.4))
            path.addLine(to: CGPoint(x: center.x - 4.4, y: center.y))
            path.closeSubpath()
        case .red:
            path.move(to: CGPoint(x: center.x, y: center.y + 4.6))
            path.addLine(to: CGPoint(x: center.x + 4.4, y: center.y - 3.4))
            path.addLine(to: CGPoint(x: center.x - 4.4, y: center.y - 3.4))
            path.closeSubpath()
        }
        return path
    }

    private static func drawCoreMark(in context: CGContext, center: CGPoint, style: (level: SeverityLevel, isTemplate: Bool)) {
        context.saveGState()
        if style.isTemplate {
            context.setBlendMode(.clear)
            context.fillEllipse(in: CGRect(x: center.x - 1.7, y: center.y + 0.3, width: 1.6, height: 1.6))
            context.restoreGState()
            return
        }
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
        context.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
        context.setLineWidth(1.2)
        context.setLineCap(.round)
        switch style.level {
        case .green:
            context.fillEllipse(in: CGRect(x: center.x - 1.7, y: center.y + 0.3, width: 1.6, height: 1.6))
        case .yellow:
            context.move(to: CGPoint(x: center.x - 1.8, y: center.y))
            context.addLine(to: CGPoint(x: center.x - 0.5, y: center.y - 1.4))
            context.addLine(to: CGPoint(x: center.x + 1.9, y: center.y + 1.5))
            context.strokePath()
        case .orange:
            context.fillEllipse(in: CGRect(x: center.x - 0.8, y: center.y - 0.8, width: 1.6, height: 1.6))
        case .red:
            context.move(to: CGPoint(x: center.x, y: center.y + 2.2))
            context.addLine(to: CGPoint(x: center.x, y: center.y - 0.4))
            context.strokePath()
            context.fillEllipse(in: CGRect(x: center.x - 0.6, y: center.y - 2.3, width: 1.2, height: 1.2))
        }
        context.restoreGState()
    }
}

struct MenuBarLabel: View {
    let severity: MenuBarSeverity
    let inboxContext: InboxContext
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let count = inboxContext.countedEntries.count
        let isListening = VoiceControlCoordinator.shared.mode.isOn
        let severity = inboxContext.tasks.settings.alerts.isShown(.agents) ? severity : MenuBarSeverity(counts: [:])
        return HStack(spacing: 4) {
            Image(nsImage: icon(for: severity, isListening: isListening))
                .renderingMode(severity.level == .green ? .template : .original)
            if let badge = MenuBarBadge.text(count: count) {
                Text(badge)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [severity.accessibilityLabel, MenuBarBadge.accessibilityLabel(count: count), isListening ? "Voice Control is on" : nil]
                .compactMap { $0 }.joined(separator: ", "))
    }

    private func icon(for severity: MenuBarSeverity, isListening: Bool) -> NSImage {
        let image = MenuBarIcon.image(severity: severity, isHighContrast: contrast == .increased)
        return isListening ? MenuBarIcon.addingMicrophone(to: image) : image
    }
}
