// Draws the app icon: three tiles on a gradient. Run `swift scripts/make-icon.swift` after changing it.
import AppKit

let folder = URL(filePath: NSTemporaryDirectory()).appending(path: "AppIcon.iconset")
try? FileManager.default.removeItem(at: folder)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int, _ name: String) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x * scale, y: y * scale, width: w * scale, height: h * scale),
                     xRadius: r * scale, yRadius: r * scale)
    }
    NSGradient(starting: NSColor(srgbRed: 0.71, green: 0.48, blue: 0.94, alpha: 1),
               ending: NSColor(srgbRed: 0.36, green: 0.36, blue: 0.84, alpha: 1))!
        .draw(in: rounded(100, 100, 824, 824, 186), angle: -55)
    // The middle tile is the one in focus.
    NSColor.white.withAlphaComponent(0.45).setFill()
    rounded(216, 290, 150, 444, 40).fill()
    rounded(658, 290, 150, 444, 40).fill()
    NSColor.white.setFill()
    rounded(396, 250, 232, 524, 52).fill()
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}

for size in [16, 32, 128, 256, 512] {
    try draw(size, "icon_\(size)x\(size).png")
    try draw(size * 2, "icon_\(size)x\(size)@2x.png")
}
let tool = Process()
tool.executableURL = URL(filePath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", folder.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
