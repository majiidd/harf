// Draws Resources/Harf.icns: `swift scripts/make-icon.swift Resources/Harf.icns`
import AppKit

func draw(_ pixels: Int) -> Data {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // Apple's icon grid: an 824 pt tile centred in 1024.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(colors: [
        NSColor(red: 0.13, green: 0.33, blue: 0.75, alpha: 1), NSColor(red: 0.07, green: 0.68, blue: 0.67, alpha: 1),
    ])!.draw(in: tile, angle: 125)

    // ح in the middle, with sound coming in from the right, where Persian begins.
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "ح", attributes: [
        .font: NSFont.systemFont(ofSize: 560, weight: .bold), .foregroundColor: NSColor.white,
    ]))
    let glyph = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    context.textPosition = CGPoint(x: 430 - glyph.midX, y: 512 - glyph.midY)
    CTLineDraw(line, context)
    NSColor.white.setFill()
    for (index, height) in [150.0, 270, 110].enumerated() {
        let bar = NSRect(x: 690 + Double(index) * 62, y: 512 - height / 2, width: 32, height: height)
        NSBezierPath(roundedRect: bar, xRadius: 16, yRadius: 16).fill()
    }
    return image.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appendingPathComponent("Harf-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", output.path])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(iconutil.terminationStatus)
