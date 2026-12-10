// The icon concepts tried before the side-eye shipped, kept for the --concepts contact sheet.
import AppKit

extension IconArt {
    static let concepts: [(name: String, face: (Unit) -> Void)] = [
        ("A. Curtain peek", curtain), ("B. Side-eye", sideEye), ("C. Keyhole", keyhole),
    ]

    /// Velvet stage curtains, parted just enough for two eyes to peek out.
    static func curtain(_ u: Unit) {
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


    /// A brass keyhole on a teal door, with an eye peering through.
    static func keyhole(_ u: Unit) {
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
}
