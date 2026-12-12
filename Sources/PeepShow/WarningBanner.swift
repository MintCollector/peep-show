import AppKit
import PeepShowCore
import SwiftUI

/// What the banner shows under the headline: the trigger icons and two lines.
struct BannerContent: Equatable {
    let reasons: String
    let apps: String
    /// The triggers whose icons are lit.
    let lit: Set<Sensor>

    init(reasons: String, apps: String, lit: Set<Sensor>) {
        self.reasons = reasons
        self.apps = apps
        self.lit = lit
    }

    init(_ d: Decision) {
        self.init(reasons: Describe.reasons(d), apps: Describe.windows(d), lit: BannerIcons.lit(d))
    }

    static let test = BannerContent(reasons: "Test warning", apps: "Only you can see this", lit: Set(BannerIcons.order))
}

/// The warning banner, styled per level. Its window is kept out of screen shares and recordings.
@MainActor
final class WarningBanner {
    private var panel: NSPanel?
    private var raiseTimer: Timer?
    /// What's on screen now, so an unchanged refresh doesn't rebuild the view (and restart its flash).
    private var shown: (content: BannerContent, placement: BannerPlacement, style: WarningStyle, look: BannerLook)?
    var onDismiss: (DismissChoice) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onHide: () -> Void = {}

    func show(_ content: BannerContent, placement: BannerPlacement, style: WarningStyle, look: BannerLook) {
        if let shown, shown.content == content, shown.placement == placement, shown.style == style, shown.look == look { return }
        guard case let .display(id) = placement,
              let screen = NSScreen.screens.first(where: { $0.displayID == id }) ?? NSScreen.main else { return }
        let view = BannerView(look: look, title: style.displayText, reasons: content.reasons, apps: content.apps, lit: content.lit,
                              big: style.size != .medium, flash: style.flash, color: style.color.swiftUI,
                              // Decided by what's drawn, not the clock: the test banner's button
                              // closes nothing even if its time runs out mid-click.
                              close: content == .test ? {} : { [weak self] in self?.onClose() },
                              hide: content == .test ? {} : { [weak self] in self?.onHide() },
                              dismiss: { [weak self] in self?.onDismiss($0) })
        let p = panel ?? Self.makePanel()
        let host = NSHostingView(rootView: view)
        p.contentView = host
        let frame = look.usesSizeAndPosition
            ? Self.frame(on: screen, size: style.size, position: style.position)
            : Self.frame(on: screen, look: look, size: host.fittingSize)
        p.setFrame(frame, display: true)
        // The shadow follows the look's shape. Recompute it once SwiftUI has drawn the new look.
        DispatchQueue.main.async { [weak p] in p?.invalidateShadow() }
        p.orderFrontRegardless()
        panel = p
        shown = (content, placement, style, look)
        // Something else at the same level can still cover it: re-raise every second.
        if raiseTimer == nil {
            raiseTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak p] _ in
                MainActor.assumeIsolated { p?.orderFrontRegardless() }
            }
        }
    }

    func hide() {
        shown = nil
        raiseTimer?.invalidate()
        raiseTimer = nil
        panel?.orderOut(nil)
    }

    static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.sharingType = .none
        // The top level macOS allows apps (above menus, notifications and call toolbars).
        p.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }

    /// Where an Apple-style look sits: the card top right, the capsule top centre, the alert centred.
    static func frame(on screen: NSScreen, look: BannerLook, size: NSSize) -> NSRect {
        let area = screen.visibleFrame
        let (w, h) = (size.width, size.height)
        return switch look {
        case .card: NSRect(x: area.maxX - w - 16, y: area.maxY - h - 12, width: w, height: h)
        case .capsule: NSRect(x: area.midX - w / 2, y: area.maxY - h - 12, width: w, height: h)
        case .alert, .bold: NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
        }
    }

    static func frame(on screen: NSScreen, size: BannerSize, position: BannerPosition) -> NSRect {
        let area = screen.visibleFrame
        let (w, h): (CGFloat, CGFloat) = switch size {
        case .medium: (440, 110)
        case .large: (min(720, area.width - 40), 170)
        case .fullWidth: (area.width - 40, 200)
        }
        return switch position {
        case .top: NSRect(x: area.midX - w / 2, y: area.maxY - h - 12, width: w, height: h)
        case .topRight: NSRect(x: area.maxX - w - 16, y: area.maxY - h - 12, width: w, height: h)
        case .center: NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
        }
    }
}

struct BannerView: View {
    var look: BannerLook = .bold
    let title: String
    let reasons: String
    let apps: String
    let lit: Set<Sensor>
    let big: Bool
    let flash: Bool
    let color: Color
    let close: () -> Void
    let hide: () -> Void
    let dismiss: (DismissChoice) -> Void
    /// Dismiss was clicked: the buttons become the two ways to dismiss. Drawn in the banner, not
    /// as a pop-up menu, which a screen share would show and the banner would cover.
    @State var choosingDismiss = false

    var body: some View {
        switch look {
        case .card: card
        case .capsule: capsule
        case .alert: alert
        case .bold: bold
        }
    }

    /// Back, then each way to dismiss.
    @ViewBuilder func dismissChoices(_ style: some ButtonStyle) -> some View {
        Button { choosingDismiss = false } label: { Image(systemName: "chevron.left") }
            .buttonStyle(style).accessibilityLabel("Back")
        ForEach(DismissChoice.allCases, id: \.self) { choice in
            Button(choice.shortTitle) { dismiss(choice) }.buttonStyle(style)
        }
    }

    /// A solid slab of the level's colour, sized by the Size setting.
    private var bold: some View {
        HStack(alignment: .center, spacing: 16) {
            // Peep Show's own face, not a warning sign: harmless if a share ever shows it.
            AppIconView(size: big ? 84 : 44)
            VStack(alignment: .leading, spacing: big ? 4 : 2) {
                Text(title).font(.system(size: big ? 30 : 18, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: big ? 8 : 5) {
                    ForEach(BannerIcons.order, id: \.self) { sensor in
                        SensorChip(sensor: sensor, on: lit.contains(sensor), big: big, color: color)
                    }
                }
                if !reasons.isEmpty { Text(reasons).font(.system(size: big ? 17 : 12, weight: .semibold)).lineLimit(2) }
                if !apps.isEmpty { Text(apps).font(.system(size: big ? 15 : 11)).opacity(0.9).lineLimit(1) }
            }
            Spacer(minLength: 8)
            // Side by side on the big banners, stacked on the medium one so the words keep their room.
            let buttons = big ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 6))
            buttons {
                // Never says "private": the banner gives nothing away if it's ever seen.
                if choosingDismiss {
                    dismissChoices(BannerButtonStyle(big: big, prominent: false, color: color))
                } else {
                    Button("Close Windows", action: close).buttonStyle(BannerButtonStyle(big: big, prominent: true, color: color))
                    Button("Hide", action: hide).buttonStyle(BannerButtonStyle(big: big, prominent: false, color: color))
                    Button("Dismiss") { choosingDismiss = true }.buttonStyle(BannerButtonStyle(big: big, prominent: false, color: color))
                }
            }
            .fixedSize()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(color))
        .flashing(flash)
    }
}

extension DismissChoice {
    /// On its own, e.g. in the menu. Never says "private": the menu may be seen.
    var title: String { self == .fiveMinutes ? "Dismiss for 5 Minutes" : "Dismiss Until Next Time" }
    /// Once Dismiss has been clicked.
    var shortTitle: String { self == .fiveMinutes ? "For 5 Minutes" : "Until Next Time" }
}

/// One trigger's icon. Live: a white disc with the icon in the banner's colour. Off: a faint
/// icon with no disc, so the two can't be confused at a glance.
private struct SensorChip: View {
    let sensor: Sensor
    let on: Bool
    let big: Bool
    let color: Color

    var body: some View {
        let d: CGFloat = big ? 34 : 22
        Image(systemName: sensor.symbol)
            .font(.system(size: big ? 16 : 11, weight: .bold))
            .foregroundStyle(on ? color : .white.opacity(0.35))
            .frame(width: d, height: d)
            .background(Circle().fill(on ? Color.white : .clear))
            .overlay(Circle().strokeBorder(.white.opacity(on ? 0 : 0.25), lineWidth: 1))
    }
}

/// White on the banner's colour for the main button, a light tint for the other. The system
/// styles barely show up on a coloured banner.
private struct BannerButtonStyle: ButtonStyle {
    let big: Bool
    let prominent: Bool
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: big ? 15 : 12, weight: prominent ? .bold : .semibold))
            .foregroundStyle(prominent ? color : .white)
            .padding(.horizontal, big ? 16 : 10)
            .padding(.vertical, big ? 9 : 5)
            .frame(maxWidth: big ? nil : .infinity)
            .background(Capsule().fill(prominent ? Color.white : Color.white.opacity(0.25)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

/// The banner's pulse, also used by its preview in Settings.
private struct Flashing: ViewModifier {
    let on: Bool
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .opacity(on && dim ? 0.55 : 1)
            .onAppear(perform: start)
            .onChange(of: on) { start() }
    }

    private func start() {
        guard on, !dim else { return }
        withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true }
    }
}

extension View {
    func flashing(_ on: Bool) -> some View { modifier(Flashing(on: on)) }
}

extension BannerColor {
    var swiftUI: Color {
        switch self {
        case .red: Color(red: 0.82, green: 0.08, blue: 0.1)
        case .orange: Color(red: 0.93, green: 0.45, blue: 0.05)
        case .yellow: Color(red: 0.85, green: 0.65, blue: 0.0)
        case .blue: Color(red: 0.1, green: 0.4, blue: 0.9)
        case .purple: Color(red: 0.5, green: 0.2, blue: 0.85)
        }
    }

    var title: String { rawValue.capitalized }
}
