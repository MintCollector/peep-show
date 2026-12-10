import AppKit
import PeepShowCore
import SwiftUI

/// The banner's two lines under the headline.
struct BannerContent: Equatable {
    let reasons: String
    let apps: String

    init(reasons: String, apps: String) {
        self.reasons = reasons
        self.apps = apps
    }

    init(_ d: Decision) {
        self.init(reasons: Describe.reasons(d), apps: Describe.windows(d))
    }

    static let test = BannerContent(reasons: "Test warning", apps: "Only you can see this")
}

/// The warning banner, styled per level. Its window is kept out of screen shares and recordings.
@MainActor
final class WarningBanner {
    private var panel: NSPanel?
    private var raiseTimer: Timer?
    /// What's on screen now, so an unchanged refresh doesn't rebuild the view (and restart its flash).
    private var shown: (content: BannerContent, placement: BannerPlacement, style: WarningStyle)?
    var onDismiss: () -> Void = {}

    func show(_ content: BannerContent, placement: BannerPlacement, style: WarningStyle) {
        if let shown, shown.content == content, shown.placement == placement, shown.style == style { return }
        guard case let .display(id) = placement,
              let screen = NSScreen.screens.first(where: { $0.displayID == id }) ?? NSScreen.main else { return }
        let frame = Self.frame(on: screen, size: style.size, position: style.position)
        let view = BannerView(title: style.displayText, reasons: content.reasons, apps: content.apps,
                              big: style.size != .medium, flash: style.flash, color: style.color.swiftUI,
                              dismiss: { [weak self] in self?.onDismiss() })
        let p = panel ?? Self.makePanel()
        p.contentView = NSHostingView(rootView: view)
        p.setFrame(frame, display: true)
        p.orderFrontRegardless()
        panel = p
        shown = (content, placement, style)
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
    let title: String
    let reasons: String
    let apps: String
    let big: Bool
    let flash: Bool
    let color: Color
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            // Peep Show's own face, not a warning sign: harmless if a share ever shows it.
            AppIconView(size: big ? 84 : 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: big ? 30 : 18, weight: .heavy))
                if !reasons.isEmpty { Text(reasons).font(.system(size: big ? 17 : 13, weight: .semibold)) }
                if !apps.isEmpty { Text(apps).font(.system(size: big ? 15 : 12)).opacity(0.9) }
            }
            Spacer(minLength: 8)
            Button("Dismiss", action: dismiss).controlSize(big ? .large : .regular)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(color))
        .flashing(flash)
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
