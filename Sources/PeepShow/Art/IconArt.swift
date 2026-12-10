import AppKit

/// Peep Show's drawn art: the app icon and the menu bar eyes. AppKit only, so `make icon`
/// compiles this same file into the icon builder (where the other icon concepts live too).
enum IconArt {
    /// Apple's grid: the shape is 824/1024 of the canvas, centred, with a soft shadow around it.
    static let insetRatio: CGFloat = 100 / 1024

    /// Draws the app icon filling `s`×`s` points in the current graphics context, with `face`
    /// drawn on the rounded square.
    static func drawAppIcon(side s: CGFloat, face: (Unit) -> Void = sideEye) {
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
        face(Unit(origin: rect.origin, size: rect.width))
        NSGraphicsContext.restoreGraphicsState()
    }

    static func appIconImage(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            drawAppIcon(side: size)
            return true
        }
    }

    // MARK: The face

    /// Two big suspicious eyes on the brand red, one eyebrow raised.
    static func sideEye(_ u: Unit) {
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

    // MARK: Pieces

    /// An eye: white ball, pupil looking along `look` (-1…1 each way), top lid covering `lid` of it.
    static func eye(_ u: Unit, cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat,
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

    static func brow(_ u: Unit, from a: (CGFloat, CGFloat), via m: (CGFloat, CGFloat), to b: (CGFloat, CGFloat)) {
        let p = NSBezierPath()
        p.move(to: u.p(a.0, a.1))
        p.curve(to: u.p(b.0, b.1), controlPoint1: u.p(m.0, m.1), controlPoint2: u.p(m.0, m.1))
        p.lineWidth = u.len(0.045)
        p.lineCapStyle = .round
        rgb(0.25, 0.0, 0.04).setStroke()
        p.stroke()
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// Unit space on the icon's square: (0,0) bottom-left, (1,1) top-right.
    struct Unit {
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
