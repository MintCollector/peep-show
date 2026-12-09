import AppKit
import PeepShowCore
import PeepShowSystem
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
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(model: model))
            let w = NSWindow(contentViewController: host)
            w.title = "Peep Show"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.sharingType = .none
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 900, height: 640))
            w.setFrameAutosaveName("PeepShowSettings")
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case overview, triggers, browsers, warning, general
    var id: Self { self }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .triggers: "Triggers"
        case .browsers: "Browsers"
        case .warning: "Warning"
        case .general: "General"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "eye.fill"
        case .triggers: "video.fill"
        case .browsers: "macwindow.on.rectangle"
        case .warning: "exclamationmark.triangle.fill"
        case .general: "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .overview: Theme.Tint.overview
        case .triggers: Theme.Tint.triggers
        case .browsers: Theme.Tint.browsers
        case .warning: Theme.Tint.warning
        case .general: Theme.Tint.general
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var section: SettingsSection?

    init(model: AppModel, section: SettingsSection = .overview) {
        self.model = model
        _section = State(initialValue: section)
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { s in
                HStack(spacing: Theme.Space.m) {
                    IconTile(symbol: s.symbol, tint: s.tint, size: 26)
                    Text(s.title).font(.system(size: 14, weight: .medium))
                }
                .padding(.vertical, 3)
                .tag(s)
            }
            .safeAreaInset(edge: .top) { brand }
            .safeAreaInset(edge: .bottom) { statusButton }
            .navigationSplitViewColumnWidth(min: Theme.Layout.sidebar, ideal: Theme.Layout.sidebar, max: 260)
        } detail: {
            switch section ?? .overview {
            case .overview: OverviewPane(model: model)
            case .triggers: TriggersPane(model: model)
            case .browsers: BrowsersPane(model: model)
            case .warning: WarningPane(model: model)
            case .general: GeneralPane(model: model)
            }
        }
        .frame(minWidth: Theme.Layout.windowMin.width, minHeight: Theme.Layout.windowMin.height)
    }

    private var brand: some View {
        HStack(spacing: Theme.Space.s) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.Brand.red, Theme.Brand.redDeep], startPoint: .top, endPoint: .bottom))
                Image(systemName: "eye.slash.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: 32, height: 32)
            Text("Peep Show").font(.system(size: 17, weight: .semibold, design: .rounded))
            Spacer()
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.m)
    }

    private var statusButton: some View {
        let s = OverallStatus(model: model)
        return Button { section = s.needsAccess ? .general : .overview } label: {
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

/// One line for the whole app's state, used in the sidebar and the overview.
@MainActor
struct OverallStatus {
    let text: String
    let detail: String
    let tint: Color
    let symbol: String
    let needsAccess: Bool

    init(model: AppModel) {
        needsAccess = !model.accessibilityGranted
        if let until = model.settings.pausedUntil, until > Date() {
            text = "Paused"
            detail = "Back on at \(until.formatted(date: .omitted, time: .shortened))."
            tint = .secondary
            symbol = "pause.circle.fill"
        } else if needsAccess {
            text = "Needs Accessibility"
            detail = "Peep Show can’t see browser windows until you allow it."
            tint = Theme.Tint.attention
            symbol = "exclamationmark.circle.fill"
        } else if model.decision.level > .none {
            text = "Warning showing"
            detail = Describe.reasons(model.decision)
            tint = Theme.Brand.red
            symbol = "exclamationmark.triangle.fill"
        } else {
            text = "Watching"
            detail = model.snapshot.live.isEmpty ? "Nothing live right now." : "Live: " + model.snapshot.live.map(Describe.reason).joined(separator: " · ")
            tint = Theme.Tint.ok
            symbol = "checkmark.shield.fill"
        }
    }
}
