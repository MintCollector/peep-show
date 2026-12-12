import AppKit
import PeepShowCore
import SwiftUI

/// The Settings window. Kept out of screen shares, since it shows what's live and private.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        let w = window ?? NSWindow.hiddenFromShares(
            NSHostingController(rootView: SettingsView(model: model)), title: "Peep Show",
            style: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]) { w in
                w.toolbarStyle = .unified
                let room = NSScreen.main?.visibleFrame.size ?? Theme.Layout.window
                w.setContentSize(NSSize(width: min(Theme.Layout.window.width, room.width),
                                        height: min(Theme.Layout.window.height, room.height)))
                // A new name when the default size changes, or the old saved size would win.
                w.setFrameAutosaveName("PeepShowSettings2")
            }
        window = w
        w.bringToFront()
    }
}

extension NSWindow {
    /// A window kept out of screen shares and recordings, since it shows what's live and private.
    static func hiddenFromShares(_ content: NSViewController, title: String, style: NSWindow.StyleMask,
                                 configure: (NSWindow) -> Void = { _ in }) -> NSWindow {
        let w = NSWindow(contentViewController: content)
        w.title = title
        w.styleMask = style
        w.titlebarAppearsTransparent = true
        w.sharingType = .none
        w.isReleasedWhenClosed = false
        configure(w)
        w.center()
        return w
    }

    func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case triggers, browsers, warning, permissions, general
    var id: Self { self }

    var title: String {
        switch self {
        case .triggers: "Triggers"
        case .browsers: "Browsers"
        case .warning: "Warning"
        case .permissions: "Permissions"
        case .general: "General"
        }
    }

    var symbol: String {
        switch self {
        case .triggers: "video.fill"
        case .browsers: "macwindow.on.rectangle"
        case .warning: "exclamationmark.triangle.fill"
        case .permissions: "hand.raised.fill"
        case .general: "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .triggers: Theme.Tint.triggers
        case .browsers: Theme.Tint.browsers
        case .warning: Theme.Tint.warning
        case .permissions: Theme.Tint.permissions
        case .general: Theme.Tint.general
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var section: SettingsSection?

    init(model: AppModel, section: SettingsSection = .triggers) {
        self.model = model
        _section = State(initialValue: section)
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { s in
                HStack(spacing: Theme.Space.m) {
                    IconTile(symbol: s.symbol, tint: s.tint, size: 26)
                    Text(s.title).font(.system(size: 14, weight: .medium))
                    if s == .permissions, !model.missing.isEmpty {
                        Spacer()
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.Tint.missing)
                            .accessibilityLabel("\(model.missing.count) missing")
                    }
                }
                .padding(.vertical, 3)
                .tag(s)
            }
            .safeAreaInset(edge: .top) { brand }
            .safeAreaInset(edge: .bottom) { statusButton }
            .navigationSplitViewColumnWidth(min: Theme.Layout.sidebar, ideal: Theme.Layout.sidebar, max: 260)
        } detail: {
            // Stacked, not inset, so a page never scrolls behind the banner.
            VStack(spacing: 0) {
                if !model.missing.isEmpty {
                    MissingPermissionBanner(missing: model.missing,
                                            review: section == .permissions ? nil : { section = .permissions })
                }
                page
            }
        }
        .frame(minWidth: Theme.Layout.windowMin.width, minHeight: Theme.Layout.windowMin.height)
    }

    @ViewBuilder private var page: some View {
        switch section ?? .triggers {
        case .triggers: TriggersPane(model: model)
        case .browsers: BrowsersPane(model: model)
        case .warning: WarningPane(model: model)
        case .permissions: PermissionsPane(model: model)
        case .general: GeneralPane(model: model)
        }
    }

    private var brand: some View {
        HStack(spacing: Theme.Space.s) {
            AppIconView(size: 40)
            Text("Peep Show").font(.system(size: 17, weight: .semibold, design: .rounded))
            Spacer()
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.m)
    }

    private var statusButton: some View {
        let s = OverallStatus(model: model)
        return Button { section = .triggers } label: {
            HStack(spacing: Theme.Space.s) {
                Circle().fill(s.tint).frame(width: 8, height: 8)
                Text(s.text).font(.callout.weight(.medium)).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.s)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(Theme.Space.m)
    }
}

/// One line for the whole app's state, used in the sidebar and on the first page.
@MainActor
struct OverallStatus {
    let text: String
    let detail: String
    let tint: Color
    let symbol: String

    init(model: AppModel) {
        if let until = model.settings.pauseEnd(now: Date()) {
            text = "Paused"
            detail = "Back on at \(until.formatted(date: .omitted, time: .shortened))."
            tint = Theme.Tint.off
            symbol = "pause.circle.fill"
        } else if !model.accessibilityGranted {
            text = "Needs Accessibility"
            detail = Permission.accessibility.detail
            tint = Theme.Tint.missing
            symbol = "exclamationmark.circle.fill"
        } else if model.decision.level > .none {
            text = "Warning showing"
            detail = Describe.reasons(model.decision)
            tint = Theme.Brand.red
            symbol = "exclamationmark.triangle.fill"
        } else {
            text = "Watching"
            let windows = model.snapshot.privateWindows.count
            detail = windows == 0 ? "No private windows open." : "\(windows) private \(windows == 1 ? "window" : "windows") open."
            tint = Theme.Tint.ok
            symbol = "checkmark.shield.fill"
        }
    }
}
