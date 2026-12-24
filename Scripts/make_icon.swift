import AppKit

let size: CGFloat = 1024
var arguments = CommandLine.arguments.dropFirst()
let macOS = arguments.first == "--macos"
if macOS { arguments.removeFirst() }
let defaultOutput = macOS
    ? "NisabBridge/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png"
    : "Nisab/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let output = arguments.first ?? defaultOutput

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let alphaInfo: CGImageAlphaInfo = macOS ? .premultipliedLast : .noneSkipLast
let canvas = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alphaInfo.rawValue)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)

let bounds = NSRect(x: 0, y: 0, width: size, height: size)
color(0x0F0F12).setFill()
if macOS {
    let tile = bounds.insetBy(dx: 100, dy: 100)
    NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185).fill()
    let scale = tile.width / size
    canvas.translateBy(x: tile.minX, y: tile.minY)
    canvas.scaleBy(x: scale, y: scale)
} else {
    bounds.fill()
}

let left: CGFloat = 192
let trackWidth: CGFloat = 640
let barHeight: CGFloat = 104
let gap: CGFloat = 64
let radius: CGFloat = 52
let groupHeight = barHeight * 3 + gap * 2
let groupTop = (size + groupHeight) / 2

let bars: [(hex: UInt32, fill: CGFloat)] = [(0xCC7C5E, 0.78), (0x7A8CF0, 0.46), (0x5BC8B0, 0.22)]
for (index, bar) in bars.enumerated() {
    let y = groupTop - barHeight - CGFloat(index) * (barHeight + gap)
    color(0xFFFFFF, alpha: 0.10).setFill()
    NSBezierPath(roundedRect: NSRect(x: left, y: y, width: trackWidth, height: barHeight), xRadius: radius, yRadius: radius).fill()
    color(bar.hex).setFill()
    NSBezierPath(roundedRect: NSRect(x: left, y: y, width: trackWidth * bar.fill, height: barHeight), xRadius: radius, yRadius: radius).fill()
}

let lineX = left + trackWidth * 0.62
let line = NSBezierPath()
line.move(to: NSPoint(x: lineX, y: groupTop + 72))
line.line(to: NSPoint(x: lineX, y: groupTop - groupHeight - 72))
line.lineWidth = 14
line.lineCapStyle = .round
color(0xF4F4F6).setStroke()
line.stroke()

NSGraphicsContext.restoreGraphicsState()
let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, canvas.makeImage()!, nil)
CGImageDestinationFinalize(destination)
