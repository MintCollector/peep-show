// Builds Resources/AppIcon.icns from IconArt (Sources/PeepShow/Art/IconArt.swift), or with
// `--concepts DIR` renders every concept and the menu bar eyes to a contact sheet. Run: make icon
import AppKit

func png(_ px: Int, _ draw: (CGFloat) -> Void) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGFloat(px))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
if args.count > 2, args[1] == "--concepts" {
    let dir = URL(fileURLWithPath: args[2])
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // One sheet: three icons across, then menu bar strips (light and dark) below.
    let w = 1560, h = 820
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(white: 0.93, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: w, height: h).fill()
    let labels = ["A. Curtain peek", "B. Side-eye", "C. Keyhole"]
    for (i, c) in IconArt.Concept.allCases.enumerated() {
        let x = CGFloat(40 + i * 510)
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: x, yBy: 300)
        t.concat()
        IconArt.drawAppIcon(c, side: 460)
        NSGraphicsContext.restoreGraphicsState()
        // Small sizes too, as in the Dock and Finder lists.
        for (j, sz) in [64, 32, 16].enumerated() {
            NSGraphicsContext.saveGraphicsState()
            let t2 = NSAffineTransform()
            t2.translateX(by: x + 470 - CGFloat(sz), yBy: CGFloat(250 - j * 80) - 10)
            t2.concat()
            IconArt.drawAppIcon(c, side: CGFloat(sz))
            NSGraphicsContext.restoreGraphicsState()
        }
        (labels[i] as NSString).draw(at: NSPoint(x: x + 20, y: 250),
                                     withAttributes: [.font: NSFont.systemFont(ofSize: 34, weight: .semibold)])
    }
    // Menu bar eyes, 4x, on a light and a dark bar.
    for (row, dark) in [false, true].enumerated() {
        let y = CGFloat(110 - row * 90)
        (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.98, alpha: 1)).setFill()
        NSRect(x: 40, y: y, width: 1000, height: 80).fill()
        let names = ["idle", "live", "warning", "blind"]
        for (k, g) in IconArt.Glyph.allCases.enumerated() {
            let img = IconArt.menuGlyph(g)
            let tinted = NSImage(size: img.size, flipped: false) { r in
                img.draw(in: r)
                let tint: NSColor = g == .warning ? .systemRed : g == .blind ? .systemOrange : (dark ? .white : .black)
                tint.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: NSRect(x: 70 + CGFloat(k) * 240, y: y + 8, width: 88, height: 64))
            (names[k] as NSString).draw(at: NSPoint(x: 170 + CGFloat(k) * 240, y: y + 28),
                                        withAttributes: [.font: NSFont.systemFont(ofSize: 20),
                                                         .foregroundColor: dark ? NSColor.white : NSColor.black])
        }
    }
    ("Menu bar eyes (all concepts)" as NSString).draw(at: NSPoint(x: 1070, y: 90),
        withAttributes: [.font: NSFont.systemFont(ofSize: 26, weight: .semibold)])
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("icon-concepts.png"))
    print("wrote \(dir.path)/icon-concepts.png")
    exit(0)
}

let out = args[1]
let iconset = URL(fileURLWithPath: out).deletingLastPathComponent().appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(base) { IconArt.drawAppIcon(IconArt.current, side: $0) }.write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(base * 2) { IconArt.drawAppIcon(IconArt.current, side: $0) }.write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out]
try p.run()
p.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print("wrote \(out)")
