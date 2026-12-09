// hidetest: does a window marked "don't share" stay out of screen captures?
// Shows test squares on the main display, records the screen, then reports
// the colour seen at each square's centre in a screenshot and a video frame.
// Build: swiftc -O probe/hidetest.swift -o build/hidetest

import AppKit
import AVFoundation

struct Swatch { let name: String; let color: NSColor; let sharing: NSWindow.SharingType; let level: NSWindow.Level }

let swatches = [
    Swatch(name: "magenta sharingType=none",     color: .magenta, sharing: .none,     level: .statusBar),
    Swatch(name: "green sharingType=readOnly",   color: .green,   sharing: .readOnly, level: .statusBar),
    Swatch(name: "cyan sharingType=none shield", color: .cyan,    sharing: .none,
           level: NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))),
]

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.main!
var windows: [NSWindow] = []
var rects: [NSRect] = []

for (i, s) in swatches.enumerated() {
    let r = NSRect(x: screen.frame.minX + 300 + CGFloat(i) * 260, y: screen.frame.minY + 300, width: 200, height: 200)
    let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: false)
    w.backgroundColor = s.color
    w.sharingType = s.sharing
    w.level = s.level
    w.ignoresMouseEvents = true
    w.collectionBehavior = [.canJoinAllSpaces, .stationary]
    w.orderFrontRegardless()
    windows.append(w); rects.append(r)
}

func run(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = args
    try? p.run(); p.waitUntilExit()
}

/// Colour at the centre of `r` (Cocoa global coords) in an image of the main display.
func sample(_ img: CGImage, _ r: NSRect) -> String {
    let scale = CGFloat(img.width) / screen.frame.width
    let x = Int((r.midX - screen.frame.minX) * scale)
    let y = Int((screen.frame.maxY - r.midY) * scale)
    guard let crop = img.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return "?" }
    var px = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return "rgb(\(px[0]),\(px[1]),\(px[2]))"
}

let dir = FileManager.default.temporaryDirectory
let png = dir.appendingPathComponent("hidetest.png"), mov = dir.appendingPathComponent("hidetest.mov")

DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
    DispatchQueue.global().async {
        run(["-x", "-m", png.path])          // still, main display
        run(["-x", "-V", "3", mov.path])     // video, main display
        let still = NSImage(contentsOf: png)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: mov))
        let sem = DispatchSemaphore(value: 0)
        var frame: CGImage?
        gen.generateCGImageAsynchronously(for: CMTime(seconds: 1.5, preferredTimescale: 600)) { img, _, _ in
            frame = img; sem.signal()
        }
        sem.wait()
        for (s, r) in zip(swatches, rects) {
            let v = frame.map { sample($0, r) } ?? "no frame"
            print("\(s.name.padding(toLength: 30, withPad: " ", startingAt: 0)) still=\(sample(still, r))  video=\(v)")
        }
        try? FileManager.default.removeItem(at: png); try? FileManager.default.removeItem(at: mov)
        exit(0)
    }
}
app.run()
