import CoreGraphics

/// Hiding a window without minimising it: it's moved to a corner where nothing but a sliver can
/// show. That's instant, with no animation and no Dock thumbnail. Screen coordinates are the
/// Accessibility ones: origin top left, y down.
public enum Parking {
    /// macOS may keep a strip of a window's edge on screen; up to this much still counts as away.
    public static let sliver: CGFloat = 50

    /// The top-left point to move a window of this size to: just inside the bottom right or bottom
    /// left corner of a display, whichever puts the least of the window on any display.
    public static func spot(for size: CGSize, displays: [CGRect]) -> CGPoint? {
        let spots = displays.flatMap {
            [CGPoint(x: $0.maxX - 1, y: $0.maxY - 1), CGPoint(x: $0.minX - size.width + 1, y: $0.maxY - 1)]
        }
        return spots.min { visibleArea(CGRect(origin: $0, size: size), displays) < visibleArea(CGRect(origin: $1, size: size), displays) }
    }

    /// Whether at most a sliver of the window shows on every display.
    public static func isAway(_ frame: CGRect, displays: [CGRect]) -> Bool {
        displays.allSatisfy {
            let seen = $0.intersection(frame)
            return seen.isNull || min(seen.width, seen.height) <= sliver
        }
    }

    private static func visibleArea(_ frame: CGRect, _ displays: [CGRect]) -> CGFloat {
        displays.reduce(0) { sum, d in
            let seen = d.intersection(frame)
            return sum + (seen.isNull ? 0 : seen.width * seen.height)
        }
    }
}
