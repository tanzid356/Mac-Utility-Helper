// SPDX-License-Identifier: GPL-3.0-or-later
// Mac Utility Helper • 2026-12-21
import AppKit
func draw(icon: Bool) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    if icon {
        let square = NSBezierPath(roundedRect: NSRect(x: 100,y: 100,width: 824,height: 824), xRadius: 192,yRadius: 192)
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 28
        shadow.shadowOffset = NSSize(width: 0,height: -15)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.black.setFill()
        square.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [NSColor(srgbRed: 0.04, green: 0.77, blue: 0.72, alpha: 1),
                            NSColor(srgbRed: 0.02, green: 0.39, blue: 0.56, alpha: 1),
                            NSColor(srgbRed: 0.04, green: 0.10, blue: 0.26, alpha: 1)])!.draw(in: square,angle: -62)
        square.lineWidth = 5
        NSColor.white.withAlphaComponent(0.27).setStroke()
        square.stroke()
    }
    let mark = NSBezierPath()
    mark.lineJoinStyle = .round
    mark.lineCapStyle = .round
    mark.lineWidth = 99
    mark.move(to: NSPoint(x: 268,y: 318))
    mark.line(to: NSPoint(x: 268,y: 695))
    mark.line(to: NSPoint(x: 512,y: 441))
    mark.line(to: NSPoint(x: 756,y: 695))
    mark.line(to: NSPoint(x: 756,y: 493))
    NSColor.white.setStroke()
    mark.stroke()
    (icon ? NSColor(srgbRed: 0.57, green: 1, blue: 0.79, alpha: 1) : .white).setFill()
    NSBezierPath(ovalIn: NSRect(x: 691,y: 252,width: 130,height: 130)).fill()
    NSGraphicsContext.restoreGraphicsState()
    let name = icon ? "AppIcon-Default" : "logo"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Resources/Brand/\(name).png"))
}
try draw(icon: true)
try draw(icon: false)
