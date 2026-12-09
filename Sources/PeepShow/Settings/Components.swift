import AppKit
import PeepShowCore
import SwiftUI

/// A coloured rounded tile with a white symbol, like System Settings.
struct IconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.29, style: .continuous))
    }
}

/// A rounded card on the window background.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) { content }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(.separator.opacity(0.5)))
    }
}

/// Title and one line on what the pane is for.
struct PaneHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title).font(.largeTitle.weight(.bold))
            Text(subtitle).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary).tracking(0.6)
    }
}

/// A small coloured capsule: "On", "Off", "Granted".
struct Pill: View {
    let text: String
    let tint: Color
    var filled = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(filled ? .white : tint)
            .background(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14)), in: Capsule())
    }
}

/// Scrolling page with the standard margins.
struct Pane<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) { content }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: Theme.Layout.content, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
    }
}

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String) -> NSImage {
        if let hit = cache[bundleID] { return hit }
        let image = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application)
        cache[bundleID] = image
        return image
    }

    static func isInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}

/// Apps as rows with real icons. Add picks apps from /Applications; hover shows Remove.
struct AppList: View {
    let items: [String]
    var showInstalled = false
    let onChange: ([String]) -> Void
    var emptyText = "No apps yet."

    var body: some View {
        VStack(spacing: 0) {
            if items.isEmpty {
                Text(emptyText).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Theme.Space.s)
            }
            ForEach(items, id: \.self) { id in
                AppRow(bundleID: id, showInstalled: showInstalled) { onChange(items.filter { $0 != id }) }
                if id != items.last { Divider().padding(.leading, 40) }
            }
            HStack {
                Button { add() } label: { Label("Add App…", systemImage: "plus") }
                    .buttonStyle(.borderless)
                Spacer()
            }
            .padding(.top, Theme.Space.s)
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }.filter { !items.contains($0) }
        onChange(items + ids)
    }
}

private struct AppRow: View {
    let bundleID: String
    let showInstalled: Bool
    let remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(nsImage: AppIcons.icon(for: bundleID)).resizable().interpolation(.high).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(Describe.appName(bundleID)).font(.body)
                Text(bundleID).font(.caption).foregroundStyle(.tertiary)
            }
            Spacer()
            if showInstalled && !AppIcons.isInstalled(bundleID) { Pill(text: "Not installed", tint: .secondary) }
            Button(action: remove) { Image(systemName: "minus.circle.fill").font(.title3) }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .opacity(hover ? 1 : 0.0)
                .help("Remove")
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

extension Sensor {
    var title: String {
        switch self {
        case .camera: "Camera"
        case .mic: "Microphone"
        case .screen: "Screen sharing"
        case .vnc: "Remote control"
        }
    }

    var detail: String {
        switch self {
        case .camera: "Any app turns on a camera."
        case .mic: "Any app records from a mic. A private tab's sound can reach the call."
        case .screen: "Any app shares or records your screen: Zoom, Teams, Meet, QuickTime."
        case .vnc: "Someone connects with Apple Screen Sharing."
        }
    }

    var symbol: String {
        switch self {
        case .camera: "video.fill"
        case .mic: "mic.fill"
        case .screen: "rectangle.on.rectangle"
        case .vnc: "display.2"
        }
    }

    var tint: Color {
        switch self {
        case .camera: Theme.Tint.camera
        case .mic: Theme.Tint.mic
        case .screen: Theme.Tint.screen
        case .vnc: Theme.Tint.vnc
        }
    }
}

extension AppModel {
    /// A binding to one setting that saves on every change.
    func binding<T>(_ path: WritableKeyPath<PeepShowCore.Settings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: path] }, set: { v in self.update { $0[keyPath: path] = v } })
    }
}

/// A title and a line of detail, with a switch on the right edge.
struct SwitchRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var detailTint: Color = .secondary

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(detailTint)
            }
            Spacer(minLength: Theme.Space.l)
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}
