import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct IconSize {
    let points: Int
    let scale: Int

    var pixels: Int { points * scale }
    var fileName: String { scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png" }
}

let sizes = [16, 32, 128, 256, 512].flatMap { [IconSize(points: $0, scale: 1), IconSize(points: $0, scale: 2)] }
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
let pointCenter = CGPoint(x: 100, y: 112)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    let red = CGFloat((hex >> 16) & 0xff) / 255
    let green = CGFloat((hex >> 8) & 0xff) / 255
    let blue = CGFloat(hex & 0xff) / 255
    return CGColor(colorSpace: colorSpace, components: [red, green, blue, alpha]) ?? CGColor(gray: 0, alpha: 1)
}

func gradient(_ colors: [CGColor], locations: [CGFloat]) -> CGGradient? {
    CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations)
}

func degrees(_ value: CGFloat) -> CGFloat { value * .pi / 180 }

func drawTile(in context: CGContext) {
    let tileRect = CGRect(x: 8, y: 8, width: 184, height: 184)
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: 42, cornerHeight: 42, transform: nil)
    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    if let background = gradient([color(0x26304a), color(0x0b0f1d)], locations: [0, 1]) {
        context.drawLinearGradient(background, start: CGPoint(x: 8, y: 8), end: CGPoint(x: 192, y: 192), options: [])
    }
    if let sheen = gradient([color(0xffffff, alpha: 0.22), color(0xffffff, alpha: 0)], locations: [0, 0.45]) {
        context.drawLinearGradient(sheen, start: CGPoint(x: 100, y: 8), end: CGPoint(x: 100, y: 192), options: [])
    }
    context.restoreGState()
    context.addPath(CGPath(roundedRect: tileRect.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 41.5, cornerHeight: 41.5, transform: nil))
    context.setStrokeColor(color(0xffffff, alpha: 0.18))
    context.setLineWidth(1)
    context.strokePath()
}

func strokeArc(in context: CGContext, radius: CGFloat, middleAngle: CGFloat, style: (color: CGColor, width: CGFloat, dashes: [CGFloat])) {
    context.saveGState()
    context.setStrokeColor(style.color)
    context.setLineWidth(style.width)
    context.setLineCap(.round)
    context.setLineDash(phase: 0, lengths: style.dashes)
    context.addArc(
        center: pointCenter,
        radius: radius,
        startAngle: degrees(middleAngle - 45),
        endAngle: degrees(middleAngle + 45),
        clockwise: false
    )
    context.strokePath()
    context.restoreGState()
}

func drawPoint(in context: CGContext, radius: CGFloat) {
    if let glow = gradient(
        [color(0xffffff), color(0xa8d4ff, alpha: 0.7), color(0xa8d4ff, alpha: 0)],
        locations: [0, 0.4, 1]
    ) {
        context.drawRadialGradient(glow, startCenter: pointCenter, startRadius: 0, endCenter: pointCenter, endRadius: radius * 2.6, options: [])
    }
    context.setFillColor(color(0xffffff))
    context.fillEllipse(in: CGRect(x: pointCenter.x - radius, y: pointCenter.y - radius, width: radius * 2, height: radius * 2))
}

func drawSweep(in context: CGContext) {
    let sweep = CGMutablePath()
    sweep.move(to: CGPoint(x: 40, y: 52))
    sweep.addCurve(to: CGPoint(x: 160, y: 52), control1: CGPoint(x: 70, y: 26), control2: CGPoint(x: 130, y: 26))
    let outline = sweep.copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 10)
    context.saveGState()
    context.addPath(outline)
    context.clip()
    if let band = gradient([color(0x0a84ff), color(0xff9f0a), color(0x30d158)], locations: [0, 0.55, 1]) {
        context.drawLinearGradient(
            band, start: CGPoint(x: 40, y: 60), end: CGPoint(x: 160, y: 30), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    context.restoreGState()
}

func drawFullArt(in context: CGContext) {
    drawPoint(in: context, radius: 9)
    let blue = color(0x0a84ff)
    strokeArc(in: context, radius: 34, middleAngle: 180, style: (blue, 10, []))
    strokeArc(in: context, radius: 34, middleAngle: 0, style: (blue, 10, []))
    strokeArc(in: context, radius: 62, middleAngle: 180, style: (color(0xff9f0a), 10, [34, 14, 60]))
    strokeArc(in: context, radius: 62, middleAngle: 0, style: (color(0x30d158), 10, [60, 14, 34]))
    drawSweep(in: context)
}

func drawSimplifiedArt(in context: CGContext) {
    context.setFillColor(color(0xffffff))
    context.fillEllipse(in: CGRect(x: pointCenter.x - 14, y: pointCenter.y - 14, width: 28, height: 28))
    strokeArc(in: context, radius: 40, middleAngle: 180, style: (color(0x0a84ff), 18, []))
    strokeArc(in: context, radius: 40, middleAngle: 0, style: (color(0x30d158), 18, []))
}

func renderIcon(pixels: Int) -> CGImage? {
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard
        let context = CGContext(
            data: nil,
            width: pixels,
            height: pixels,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )
    else {
        return nil
    }
    let gridInset = CGFloat(pixels) * 100 / 1024
    let gridScale = (CGFloat(pixels) - gridInset * 2) / 184
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: 1, y: -1)
    context.translateBy(x: gridInset, y: gridInset)
    context.scaleBy(x: gridScale, y: gridScale)
    context.translateBy(x: -8, y: -8)
    drawTile(in: context)
    if pixels <= 32 {
        drawSimplifiedArt(in: context)
    } else {
        drawFullArt(in: context)
    }
    return context.makeImage()
}

func writePNG(_ image: CGImage, to url: URL) -> Bool {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        return false
    }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination)
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift scripts/makeIcon.swift <output.iconset>\n".utf8))
    exit(2)
}
let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
for size in sizes {
    guard let image = renderIcon(pixels: size.pixels), writePNG(image, to: outputDirectory.appendingPathComponent(size.fileName)) else {
        FileHandle.standardError.write(Data("makeIcon: failed at \(size.fileName)\n".utf8))
        exit(1)
    }
}
print("makeIcon: wrote \(sizes.count) images to \(outputDirectory.path)")
