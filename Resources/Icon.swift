import AppKit

// Render each macOS icon size from the same five-bar mark.
func chunk(_ type: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + Data(bytes: &length, count: 4) + payload
}
var icons = Data()
for (size, types) in [(16, ["icp4","ic11"]), (32, ["icp5","ic12"]),
                      (128, ["ic07","ic13"]), (256, ["ic08","ic14"]), (512, ["ic09","ic10"])] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = context
        let factor = CGFloat(pixels) / 1024
        context.cgContext.scaleBy(x: factor, y: factor)
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                xRadius: 185, yRadius: 185)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 22 * factor
        shadow.shadowOffset = NSSize(width: 0, height: -12 * factor)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.set()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        func rgb(_ hex: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16)/255, green: CGFloat(hex >> 8 & 255)/255,
                    blue: CGFloat(hex & 255)/255, alpha: 1)
        }
        NSGradient(starting: rgb(0x071325), ending: rgb(0x19485D))!.draw(in: tile, angle: 75)
        let bars = NSBezierPath()
        for i in 0..<5 {
            bars.appendRoundedRect(NSRect(x: 220 + 124*i, y: 280, width: 88, height: 116 + 92*i),
                                   xRadius: 44, yRadius: 44)
        }
        NSGradient(starting: rgb(0x1EDAC2), ending: rgb(0xEEFFFC))!.draw(in: bars, angle: 65)
        NSGraphicsContext.current = nil
        icons += chunk(types[scale-1], image.representation(using: .png, properties: [:])!)
    }
}
try chunk("icns", icons).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
