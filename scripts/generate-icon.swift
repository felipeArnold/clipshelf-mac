import AppKit

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func drawIcon() {
    let backgroundRect = NSRect(x: 100, y: 100, width: 824, height: 824)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.shadowBlurRadius = 28
    shadow.set()
    color(0x3B5BDB).setFill()
    rounded(backgroundRect, 185).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    rounded(backgroundRect, 185).addClip()
    NSGradient(starting: color(0x7C5CFF), ending: color(0x2F7BF5))?
        .draw(in: backgroundRect, angle: -60)
    NSGradient(starting: NSColor.white.withAlphaComponent(0.22), ending: NSColor.white.withAlphaComponent(0))?
        .draw(in: NSRect(x: 100, y: 520, width: 824, height: 404), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    let boardRect = NSRect(x: 290, y: 205, width: 444, height: 574)

    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: 512, yBy: 492)
    transform.rotate(byDegrees: 9)
    transform.translateX(by: -512, yBy: -492)
    transform.concat()
    color(0xFFFFFF, alpha: 0.5).setFill()
    rounded(boardRect, 58).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    let boardShadow = NSShadow()
    boardShadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    boardShadow.shadowOffset = NSSize(width: 0, height: -10)
    boardShadow.shadowBlurRadius = 24
    boardShadow.set()
    color(0xFFFFFF).setFill()
    rounded(boardRect, 58).fill()
    NSGraphicsContext.restoreGraphicsState()

    let barColor = color(0x5B5FEF, alpha: 0.9)
    barColor.setFill()
    rounded(NSRect(x: 352, y: 560, width: 320, height: 42), 21).fill()
    color(0x5B5FEF, alpha: 0.55).setFill()
    rounded(NSRect(x: 352, y: 470, width: 320, height: 42), 21).fill()
    rounded(NSRect(x: 352, y: 380, width: 320, height: 42), 21).fill()
    rounded(NSRect(x: 352, y: 290, width: 200, height: 42), 21).fill()

    color(0x1E2A5E).setFill()
    rounded(NSRect(x: 412, y: 725, width: 200, height: 108), 34).fill()
    color(0xFFFFFF).setFill()
    rounded(NSRect(x: 462, y: 782, width: 100, height: 26), 13).fill()
}

func render(size: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        return nil
    }
    context.imageInterpolation = .high
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let scale = CGFloat(size) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("uso: generate-icon.swift <pasta .iconset>\n".utf8))
    exit(1)
}

let outputDirectory = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

let variants: [(name: String, size: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]

for variant in variants {
    guard let data = render(size: variant.size) else {
        FileHandle.standardError.write(Data("falha ao renderizar \(variant.name)\n".utf8))
        exit(1)
    }
    try data.write(to: outputDirectory.appendingPathComponent("\(variant.name).png"))
}
