import AppKit
import PeepShowCore
import SwiftUI

// The Apple-style banner looks: a notification card, a dark capsule and an alert. Colour is only an
// accent here: the live icons, the dot and the Close Windows button.

/// Frosted glass that blurs whatever is behind the banner's window. Snapshots blur within the
/// window instead, since an offscreen render has nothing behind it.
struct Glass: NSViewRepresentable {
    @MainActor static var withinWindow = false
    /// Corner radius. Behind-window blur ignores SwiftUI's clip, so the mask rounds it.
    let radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = Self.withinWindow ? .withinWindow : .behindWindow
        v.state = .active
        v.maskImage = Self.mask(radius: radius)
        return v
    }

    /// A stretchable rounded rectangle: the corners stay round at any size.
    static func mask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// The "you're live" dot. Pulses when the level's Flash is on.
private struct LiveDot: View {
    let color: Color
    let size: CGFloat
    let flash: Bool

    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .shadow(color: color.opacity(0.8), radius: size / 2)
            .flashing(flash)
    }
}

/// The four trigger icons: live ones in `on`, the rest in `off`.
private struct TriggerIcons: View {
    let lit: Set<Sensor>
    let size: CGFloat
    let on: Color
    let off: Color
    var flash = false

    var body: some View {
        HStack(spacing: size * 0.7) {
            ForEach(BannerIcons.order, id: \.self) { sensor in
                let live = lit.contains(sensor)
                Image(systemName: sensor.symbol)
                    .foregroundStyle(live ? on : off)
                    .shadow(color: live && flash ? on.opacity(0.7) : .clear, radius: 4)
                    .flashing(live && flash)
            }
        }
        .font(.system(size: size, weight: .semibold))
    }
}

/// A flat rounded button: filled with the accent for Close Windows, a soft grey for Dismiss.
private struct FlatButtonStyle: ButtonStyle {
    let prominent: Bool
    let accent: Color
    var size: CGFloat = 12
    var fullWidth = false
    var capsule = false
    var onDark = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: capsule ? 100 : 7, style: .continuous)
        configuration.label
            .font(.system(size: size, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? accent.labelOnAccent : onDark ? Color.white.opacity(0.9) : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, fullWidth ? 7 : 5)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(shape.fill(prominent ? accent : onDark ? Color.white.opacity(0.14) : Color.primary.opacity(0.08)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(shape)
    }
}

extension BannerView {
    /// Like a macOS notification, top right.
    var card: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIconView(size: 40)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    LiveDot(color: color, size: 8, flash: flash)
                    Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                }
                if !reasons.isEmpty { Text(reasons).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2) }
                if !apps.isEmpty { Text(apps).font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(1) }
                HStack(spacing: 8) {
                    TriggerIcons(lit: lit, size: 13, on: color, off: Color.secondary.opacity(0.45))
                    Spacer(minLength: 8)
                    if choosingDismiss {
                        dismissChoices(FlatButtonStyle(prominent: false, accent: color))
                    } else {
                        Button("Dismiss") { choosingDismiss = true }.buttonStyle(FlatButtonStyle(prominent: false, accent: color))
                        Button("Hide", action: hide).buttonStyle(FlatButtonStyle(prominent: false, accent: color))
                        Button("Close Windows", action: close).buttonStyle(FlatButtonStyle(prominent: true, accent: color))
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(width: 490)
        .background(Glass(radius: 18))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
    }

    /// A dark bar at the top centre, like the Now Playing pop-up.
    var capsule: some View {
        HStack(spacing: 14) {
            LiveDot(color: color, size: 10, flash: flash)
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                .layoutPriority(-1)
            TriggerIcons(lit: lit, size: 13, on: .white, off: .white.opacity(0.28)).fixedSize()
            Spacer(minLength: 8)
            if choosingDismiss {
                dismissChoices(FlatButtonStyle(prominent: false, accent: color, capsule: true, onDark: true)).fixedSize()
            } else {
                Button("Close Windows", action: close)
                    .buttonStyle(FlatButtonStyle(prominent: true, accent: color, capsule: true, onDark: true)).fixedSize()
                Button("Hide", action: hide)
                    .buttonStyle(FlatButtonStyle(prominent: false, accent: color, capsule: true, onDark: true)).fixedSize()
                Button("Dismiss") { choosingDismiss = true }
                    .buttonStyle(FlatButtonStyle(prominent: false, accent: color, capsule: true, onDark: true)).fixedSize()
            }
        }
        .padding(.leading, 18).padding(.trailing, 8)
        .frame(width: 630, height: 46)
        .background(Capsule().fill(Color.black.opacity(0.88)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
    }

    /// Like a macOS alert, centred.
    var alert: some View {
        VStack(spacing: 10) {
            AppIconView(size: 56)
            // Capped so a long custom headline can't push the buttons off screen.
            Text(title).font(.system(size: 15, weight: .bold)).multilineTextAlignment(.center).lineLimit(3)
            TriggerIcons(lit: lit, size: 16, on: color, off: Color.secondary.opacity(0.45), flash: flash)
                .padding(.vertical, 2)
            if !reasons.isEmpty || !apps.isEmpty {
                Text([reasons, apps].filter { !$0.isEmpty }.joined(separator: "\n"))
                    .font(.system(size: 12)).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Two buttons either way, so the alert keeps its size.
            VStack(spacing: 10) {
                if choosingDismiss {
                    ForEach(DismissChoice.allCases, id: \.self) { choice in
                        Button(choice.title) { dismiss(choice) }
                            .buttonStyle(FlatButtonStyle(prominent: false, accent: color, size: 13, fullWidth: true))
                    }
                } else {
                    Button("Close Windows", action: close)
                        .buttonStyle(FlatButtonStyle(prominent: true, accent: color, size: 13, fullWidth: true))
                    Button("Hide", action: hide)
                        .buttonStyle(FlatButtonStyle(prominent: false, accent: color, size: 13, fullWidth: true))
                }
            }
            .padding(.top, 6)
        }
        .padding(18)
        .frame(width: 290)
        .background(Glass(radius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        // Dismiss is an ✕ in the corner, like a macOS notification's close button. Then it goes back.
        .overlay(alignment: .topLeading) {
            Button { choosingDismiss.toggle() } label: {
                Image(systemName: choosingDismiss ? "chevron.left" : "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choosingDismiss ? "Back" : "Dismiss")
            .padding(10)
        }
    }
}

extension Color {
    /// Text on a button filled with this colour: dark on the yellow accent, which white can't be read on.
    var labelOnAccent: Color { self == BannerColor.yellow.swiftUI ? .black.opacity(0.85) : .white }
}
