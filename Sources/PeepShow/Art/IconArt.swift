import AppKit

/// Peep Show's drawn art: the app icon and the menu bar eyes. AppKit only, so `make icon`
/// compiles this same file into the icon builder.
enum IconArt {
    enum Concept: String, CaseIterable { case curtain, sideEye, keyhole }

    /// The concept the app ships with.
    static let current: Concept = .sideEye

    /// Apple's grid: the shape is 824/1024 of the canvas, centred, with a soft shadow around it.
    static let insetRatio: CGFloat = 100 / 1024

    /// Draws the app icon filling `s`×`s` points in the current graphics context.
    static func drawAppIcon(_ concept: Concept, side s: CGFloat) {
        let inset = s * insetRatio
        let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        let shape = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = s * 0.02
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
        shadow.set()
        NSColor.black.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        // Unit space: (0,0) bottom-left of the shape, (1,1) top-right.
        let u = Unit(origin: rect.origin, size: rect.width)
        switch concept {
        case .curtain: curtain(u)
        case .sideEye: sideEye(u)
        case .keyhole: keyhole(u)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    static func appIconImage(_ concept: Concept = current, size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            drawAppIcon(concept, side: size)
            return true
        }
    }

    // MARK: Concepts

    /// Velvet stage curtains, parted just enough for two eyes to peek out.
    private static func curtain(_ u: Unit) {
        u.fill(u.rect(0, 0, 1, 1), NSGradient(colors: [rgb(0.16, 0.02, 0.06), rgb(0.04, 0, 0.02)])!, angle: -90)
        // Spotlight on the gap.
        NSGradient(colors: [rgb(1, 0.85, 0.55, 0.35), rgb(1, 0.85, 0.55, 0)])!
            .draw(in: u.oval(0.5, 0.48, 0.3, 0.32), relativeCenterPosition: .zero)
        eye(u, cx: 0.425, cy: 0.5, rx: 0.07, ry: 0.085, look: (-0.35, -0.2), lid: 0.18, lidColor: rgb(0.1, 0.01, 0.04))
        eye(u, cx: 0.575, cy: 0.5, rx: 0.07, ry: 0.085, look: (-0.35, -0.2), lid: 0.18, lidColor: rgb(0.1, 0.01, 0.04))
        let folds = NSGradient(colors: [rgb(0.55, 0.02, 0.08), rgb(0.85, 0.1, 0.15), rgb(0.5, 0.02, 0.07),
                                        rgb(0.88, 0.12, 0.17), rgb(0.48, 0.01, 0.06), rgb(0.8, 0.08, 0.13)])!
        let left = NSBezierPath()
        left.move(to: u.p(0, 0))
        left.line(to: u.p(0, 1))
        left.line(to: u.p(0.46, 1))
        left.curve(to: u.p(0.33, 0.47), controlPoint1: u.p(0.43, 0.75), controlPoint2: u.p(0.33, 0.6))
        left.curve(to: u.p(0.2, 0), controlPoint1: u.p(0.33, 0.3), controlPoint2: u.p(0.24, 0.12))
        left.close()
        folds.draw(in: left, angle: 0)
        let right = NSBezierPath()
        right.move(to: u.p(1, 0))
        right.line(to: u.p(1, 1))
        right.line(to: u.p(0.54, 1))
        right.curve(to: u.p(0.67, 0.47), controlPoint1: u.p(0.57, 0.75), controlPoint2: u.p(0.67, 0.6))
        right.curve(to: u.p(0.8, 0), controlPoint1: u.p(0.67, 0.3), controlPoint2: u.p(0.76, 0.12))
        right.close()
        folds.draw(in: right, angle: 180)
        // Gold tiebacks.
        for x in [0.27, 0.73] {
            let tie = NSBezierPath(roundedRect: u.oval(x, 0.43, 0.07, 0.028), xRadius: u.len(0.028), yRadius: u.len(0.028))
            NSGradient(colors: [rgb(1, 0.86, 0.4), rgb(0.78, 0.52, 0.12)])!.draw(in: tie, angle: -90)
        }
        // Scalloped valance with gold trim.
        let valance = NSBezierPath()
        valance.move(to: u.p(0, 1))
        valance.line(to: u.p(0, 0.84))
        let scallops = 4
        for i in 0..<scallops {
            let x0 = CGFloat(i) / CGFloat(scallops), x1 = CGFloat(i + 1) / CGFloat(scallops)
            valance.curve(to: u.p(x1, 0.84), controlPoint1: u.p(x0 + 0.03, 0.74), controlPoint2: u.p(x1 - 0.03, 0.74))
        }
        valance.line(to: u.p(1, 1))
        valance.close()
        NSGradient(colors: [rgb(0.75, 0.05, 0.1), rgb(0.45, 0.01, 0.05)])!.draw(in: valance, angle: -90)
        rgb(1, 0.8, 0.3).setStroke()
        valance.lineWidth = u.len(0.018)
        valance.stroke()
    }

    /// Two big suspicious eyes on the brand red, one eyebrow raised.
    private static func sideEye(_ u: Unit) {
        u.fill(u.rect(0, 0, 1, 1), NSGradient(colors: [rgb(0.95, 0.24, 0.26), rgb(0.62, 0.04, 0.09)])!, angle: -90)
        let lid = rgb(0.7, 0.06, 0.11)
        eye(u, cx: 0.32, cy: 0.47, rx: 0.15, ry: 0.17, look: (0.55, -0.15), lid: 0.42, lidColor: lid)
        eye(u, cx: 0.68, cy: 0.47, rx: 0.15, ry: 0.17, look: (0.55, -0.15), lid: 0.3, lidColor: lid)
        brow(u, from: (0.18, 0.72), via: (0.32, 0.7), to: (0.46, 0.69))
        brow(u, from: (0.55, 0.74), via: (0.68, 0.86), to: (0.82, 0.76))
        // A little smirk.
        let mouth = NSBezierPath()
        mouth.move(to: u.p(0.42, 0.2))
        mouth.curve(to: u.p(0.62, 0.22), controlPoint1: u.p(0.48, 0.16), controlPoint2: u.p(0.58, 0.16))
        mouth.lineWidth = u.len(0.035)
        mouth.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.9).setStroke()
        mouth.stroke()
    }

    /// A brass keyhole on a teal door, with an eye peering through.
    private static func keyhole(_ u: Unit) {
        u.fill(u.rect(0, 0, 1, 1), NSGradient(colors: [rgb(0.1, 0.55, 0.58), rgb(0.03, 0.27, 0.32)])!, angle: -90)
        // Door panels.
        rgb(1, 1, 1, 0.08).setStroke()
        for r in [u.rect(0.1, 0.55, 0.8, 0.35), u.rect(0.1, 0.1, 0.8, 0.38)] {
            let p = NSBezierPath(roundedRect: r, xRadius: u.len(0.03), yRadius: u.len(0.03))
            p.lineWidth = u.len(0.02)
            p.stroke()
        }
        let plate = NSBezierPath(roundedRect: u.rect(0.32, 0.17, 0.36, 0.66), xRadius: u.len(0.18), yRadius: u.len(0.18))
        NSGradient(colors: [rgb(1, 0.88, 0.48), rgb(0.82, 0.56, 0.16)])!.draw(in: plate, angle: -90)
        rgb(0.6, 0.38, 0.08).setStroke()
        plate.lineWidth = u.len(0.015)
        plate.stroke()
        let hole = NSBezierPath(ovalIn: u.oval(0.5, 0.58, 0.11, 0.11))
        let slot = NSBezierPath()
        // Same winding as the oval, so the overlap stays filled.
        slot.move(to: u.p(0.455, 0.55))
        slot.line(to: u.p(0.415, 0.29))
        slot.line(to: u.p(0.585, 0.29))
        slot.line(to: u.p(0.545, 0.55))
        slot.close()
        hole.append(slot)
        rgb(0.06, 0.03, 0.02).setFill()
        hole.fill()
        NSGraphicsContext.saveGraphicsState()
        hole.addClip()
        eye(u, cx: 0.5, cy: 0.57, rx: 0.1, ry: 0.075, look: (0.45, -0.1), lid: 0.0, lidColor: .clear)
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: Pieces

    /// An eye: white ball, pupil looking along `look` (-1…1 each way), top lid covering `lid` of it.
    private static func eye(_ u: Unit, cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat,
                            look: (CGFloat, CGFloat), lid: CGFloat, lidColor: NSColor) {
        let ball = NSBezierPath(ovalIn: u.oval(cx, cy, rx, ry))
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = u.len(0.02)
        shadow.shadowOffset = NSSize(width: 0, height: -u.len(0.008))
        shadow.set()
        NSColor.white.setFill()
        ball.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        ball.addClip()
        let pr = min(rx, ry) * 0.5
        let px = cx + look.0 * (rx - pr), py = cy + look.1 * (ry - pr)
        rgb(0.08, 0.06, 0.1).setFill()
        NSBezierPath(ovalIn: u.oval(px, py, pr, pr)).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: u.oval(px + pr * 0.35, py + pr * 0.35, pr * 0.28, pr * 0.28)).fill()
        if lid > 0 {
            let top = cy + ry, edge = top - ry * 2 * lid
            let lidPath = NSBezierPath(rect: u.rect(cx - rx, edge, rx * 2, top - edge + 0.01))
            lidColor.setFill()
            lidPath.fill()
            let line = NSBezierPath()
            line.move(to: u.p(cx - rx, edge))
            line.line(to: u.p(cx + rx, edge))
            line.lineWidth = u.len(0.022)
            rgb(0.2, 0.0, 0.03, 0.6).setStroke()
            line.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func brow(_ u: Unit, from a: (CGFloat, CGFloat), via m: (CGFloat, CGFloat), to b: (CGFloat, CGFloat)) {
        let p = NSBezierPath()
        p.move(to: u.p(a.0, a.1))
        p.curve(to: u.p(b.0, b.1), controlPoint1: u.p(m.0, m.1), controlPoint2: u.p(m.0, m.1))
        p.lineWidth = u.len(0.045)
        p.lineCapStyle = .round
        rgb(0.25, 0.0, 0.04).setStroke()
        p.stroke()
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    private struct Unit {
        let origin: NSPoint
        let size: CGFloat
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: origin.x + x * size, y: origin.y + y * size) }
        func len(_ v: CGFloat) -> CGFloat { v * size }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(origin: p(x, y), size: NSSize(width: w * size, height: h * size))
        }
        /// An oval centred at (cx, cy) with radii (rx, ry).
        func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> NSRect {
            rect(cx - rx, cy - ry, rx * 2, ry * 2)
        }
        func fill(_ r: NSRect, _ g: NSGradient, angle: CGFloat) { g.draw(in: r, angle: angle) }
    }

    // MARK: Menu bar

    enum Glyph: CaseIterable { case idle, live, warning, blind }

    /// Two little cartoon eyes for the menu bar, drawn as a template image (macOS colours it).
    static func menuGlyph(_ g: Glyph) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { _ in
            NSColor.black.set()
            for cx in [6.0, 16.0] {
                let ball = NSRect(x: cx - 4.6, y: 2.2, width: 9.2, height: 11.6)
                switch g {
                case .blind:
                    // Closed, sleepy eyes.
                    let lid = NSBezierPath()
                    lid.move(to: NSPoint(x: cx - 4.2, y: 8.5))
                    lid.curve(to: NSPoint(x: cx + 4.2, y: 8.5), controlPoint1: NSPoint(x: cx - 2, y: 5),
                              controlPoint2: NSPoint(x: cx + 2, y: 5))
                    lid.lineWidth = 1.6
                    lid.lineCapStyle = .round
                    lid.stroke()
                default:
                    let outline = NSBezierPath(ovalIn: ball.insetBy(dx: 0.7, dy: 0.7))
                    outline.lineWidth = 1.2
                    outline.stroke()
                    let (dx, r): (CGFloat, CGFloat) = switch g {
                    case .idle: (0, 1.9)
                    case .live: (1.7, 1.9)
                    case .warning: (0, 1.3)
                    case .blind: (0, 0)
                    }
                    NSBezierPath(ovalIn: NSRect(x: cx + dx - r, y: 7.4 - r, width: r * 2, height: r * 2)).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
