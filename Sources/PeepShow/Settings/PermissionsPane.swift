import PeepShowCore
import PeepShowSystem
import SwiftUI

/// Everything macOS has to allow, in one place.
struct PermissionsPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Pane {
            PaneHeader(title: "Permissions", subtitle: "What macOS has to allow. Nothing is recorded, stored or sent.")
            Card {
                ForEach(Permission.allCases, id: \.self) { permission in
                    if permission != Permission.allCases.first { Divider() }
                    row(permission)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Optional")
                PrivateTabsCard()
            }
        }
    }

    private func row(_ permission: Permission) -> some View {
        let missing = model.missing.contains(permission)
        return SettingRow(title: permission.title, detail: missing ? permission.detail : permission.purpose) {
            IconTile(symbol: permission.symbol, tint: missing ? Theme.Tint.missing : Theme.Tint.ok, size: 32)
        } trailing: {
            if missing {
                Button("Allow…") { model.allow(permission) }.buttonStyle(.borderedProminent)
            } else if permission == .loginItem, !model.settings.startAtLogin {
                Pill(text: "Not used", tint: Theme.Tint.off)
            } else {
                Pill(text: "Allowed", tint: Theme.Tint.ok)
            }
        }
    }
}

/// Across the top of every Settings page while a permission is missing.
struct MissingPermissionBanner: View {
    let missing: [Permission]
    /// Nil on the Permissions page itself.
    let review: (() -> Void)?

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "exclamationmark.triangle.fill")
            VStack(alignment: .leading, spacing: 1) {
                Text(missing.count == 1 ? "Missing permission: \(missing[0].title)" : "\(missing.count) permissions missing")
                    .font(.headline)
                Text(missing.count == 1 ? missing[0].detail : missing.map(\.title).joined(separator: ", ")).font(.callout)
            }
            Spacer(minLength: Theme.Space.m)
            if let review { Button("Fix…", action: review).controlSize(.large) }
        }
        .foregroundStyle(.black)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 1, green: 0.82, blue: 0.2), in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .padding(.horizontal, Theme.Space.m)
        .padding(.bottom, Theme.Space.s)
        // The buttons are drawn for a light background, like the yellow.
        .environment(\.colorScheme, .light)
    }
}

/// Muting only the private tabs takes set-up in each browser, so it's optional and folded.
private struct PrivateTabsCard: View {
    @State private var browsers: [String] = []
    @State private var states: [String: SoundSetup.Browser] = [:]
    @State private var expanded = false

    private var toAsk: [String] { browsers.filter { states[$0] == .notAsked } }

    var body: some View {
        Card {
            DisclosureGroup(isExpanded: $expanded) { tabs.padding(.top, Theme.Space.s) } label: {
                Text("Mute only the private tabs").font(.headline)
            }
        }
        .onAppear(perform: refresh)
        // Back from System Settings or a browser's menu: see what changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private var tabs: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SettingRow(title: "For calls in the same browser",
                       detail: "Keeps the sound of a call in a normal window. macOS asks once for each browser, and only while it’s open.") {
                if toAsk.isEmpty {
                    Button("Check Again", action: refresh)
                } else {
                    Button("Allow…") { toAsk.forEach { check($0, ask: true) } }
                }
            }
            ForEach(browsers, id: \.self) { id in
                HStack(spacing: Theme.Space.s) {
                    Image(nsImage: AppIcons.icon(for: id)).resizable().interpolation(.high).frame(width: 20, height: 20)
                    Text(Describe.appName(id))
                    Spacer()
                    status(states[id])
                }
            }
            if states.values.contains(.javaScriptOff) {
                Text("Where JavaScript is off, turn on Allow JavaScript from Apple Events in that browser: View > Developer, or Settings > Developer in Safari. Any app you let control the browser can then run code in its pages.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func status(_ state: SoundSetup.Browser?) -> some View {
        switch state {
        case nil: ProgressView().controlSize(.small)
        case .ready: Pill(text: "Ready", tint: Theme.Tint.ok)
        case .notOpen: Pill(text: "Open it first", tint: Theme.Tint.off)
        case .noAnswer: Pill(text: "No answer, check again", tint: Theme.Tint.attention)
        case .noPage: Pill(text: "Open a web page in it", tint: Theme.Tint.off)
        case .notAsked: Pill(text: "Not allowed yet", tint: Theme.Tint.attention)
        case .javaScriptOff: Pill(text: "JavaScript is off", tint: Theme.Tint.attention)
        case .unsupported: Pill(text: "Mutes the whole browser", tint: Theme.Tint.off)
        case .denied: Button("Open Settings…") { SoundSetup.openAutomationSettings() }.controlSize(.small)
        }
    }

    private func refresh() {
        browsers = SoundSetup.browsers
        for id in browsers { check(id, ask: false) }
    }

    private func check(_ id: String, ask: Bool) {
        SoundSetup.check(id, ask: ask) { state in
            DispatchQueue.main.async { MainActor.assumeIsolated { states[id] = state } }
        }
    }
}
