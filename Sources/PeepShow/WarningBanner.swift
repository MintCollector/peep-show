import AppKit
import PeepShowCore
import SwiftUI

/// The big red warning. Its window is kept out of screen shares and recordings.
@MainActor
final class WarningBanner {
    private var panel: NSPanel?
    var onDismiss: () -> Void = {}

    func show(_ d: Decision, placement: BannerPlacement, size: BannerSize, flash: Bool) {
        guard case let .display(id) = placement,
              let screen = NSScreen.screens.first(where: { $0.displayID == id }) ?? NSScreen.main else { return }
        let gentle = d.level == .gentle
        let frame = Self.frame(on: screen, size: gentle ? .medium : size, gentle: gentle)
        let view = BannerView(title: "Private window open", reasons: Describe.reasons(d), apps: Describe.windows(d),
                              big: !gentle && size != .medium, flash: flash && !gentle,
                              dismiss: { [weak self] in self?.onDismiss() })
        let p = panel ?? Self.makePanel()
        p.contentView = NSHostingView(rootView: view)
        p.setFrame(frame, display: true)
        p.orderFrontRegardless()
        panel = p
    }

    func hide() {
        panel?.orderOut(nil)
    }

    static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.sharingType = .none
        p.level = .screenSaver
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }

    static func frame(on screen: NSScreen, size: BannerSize, gentle: Bool) -> NSRect {
        let area = screen.visibleFrame
        let (w, h): (CGFloat, CGFloat) = switch size {
        case .medium: (440, 110)
        case .large: (min(720, area.width - 40), 170)
        case .fullWidth: (area.width - 40, 200)
        }
        let x = gentle ? area.maxX - w - 16 : area.midX - w / 2
        return NSRect(x: x, y: area.maxY - h - 12, width: w, height: h)
    }
}

private struct BannerView: View {
    let title: String
    let reasons: String
    let apps: String
    let big: Bool
    let flash: Bool
    let dismiss: () -> Void
    @State private var dim = false

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: big ? 44 : 28, weight: .bold))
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
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.82, green: 0.08, blue: 0.1)))
        .opacity(dim ? 0.55 : 1)
        .onAppear {
            guard flash else { return }
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true }
        }
    }
}
