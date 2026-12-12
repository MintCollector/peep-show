import AppKit
import PeepShowCore
import PeepShowSystem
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
            if showInstalled && !AppIcons.isInstalled(bundleID) { Pill(text: "Not installed", tint: Theme.Tint.off) }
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
        case .camera: "Any app using a camera"
        case .mic: "Any app recording sound"
        case .screen: "Zoom, Teams, Meet, QuickTime…"
        case .vnc: "Someone viewing this Mac"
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

extension AppModel {
    /// Start at login goes through the login item, not just the setting.
    var startAtLoginBinding: Binding<Bool> {
        Binding(get: { self.settings.startAtLogin }, set: { self.setStartAtLogin($0) })
    }
}

/// A title and a line of detail, with an optional leading icon and a control on the right edge.
struct SettingRow<Leading: View, Trailing: View>: View {
    let title: String
    let detail: String
    var detailTint: Color = .secondary
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(detailTint)
            }
            Spacer(minLength: Theme.Space.l)
            trailing
        }
    }
}

extension SettingRow where Leading == EmptyView {
    init(title: String, detail: String, detailTint: Color = .secondary, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, detail: detail, detailTint: detailTint, leading: { EmptyView() }, trailing: trailing)
    }
}

/// A title and a line of detail, with a switch on the right edge.
struct SwitchRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var detailTint: Color = .secondary

    var body: some View {
        SettingRow(title: title, detail: detail, detailTint: detailTint) { SettingSwitch(title: title, isOn: $isOn) }
    }
}

struct SettingSwitch: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View { Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden() }
}

/// A bold label on the left, a control on the right.
struct LabeledRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            content
        }
    }
}

/// Levels side by side, quietest first. The chosen one fills with its banner's colour, so Warn and
/// Critical never look alike.
struct LevelControl: View {
    @ObservedObject var model: AppModel
    let label: String
    var levels: [Level] = [.none, .gentle, .full]
    @Binding var selection: Level

    var body: some View {
        HStack(spacing: 2) {
            ForEach(levels, id: \.self) { level in
                let chosen = selection == level
                Button { selection = level } label: {
                    HStack(spacing: 4) {
                        if let symbol = level.symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)) }
                        // Sized for the bold text, so nothing shifts when the choice changes.
                        Text(level.title).font(.callout.weight(.semibold)).hidden()
                            .overlay { Text(level.title).font(.callout.weight(chosen ? .semibold : .regular)).fixedSize() }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .foregroundStyle(chosen && level != .none ? AnyShapeStyle(.white) : AnyShapeStyle(chosen ? .primary : .secondary))
                    .background {
                        if chosen {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(model.tint(for: level))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(label): \(level.title)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: selection)
    }
}

extension AppModel {
    /// A level's banner colour; grey for Off.
    func tint(for level: Level) -> Color {
        level == .none ? Color.secondary.opacity(0.3) : settings.style(for: level).color.swiftUI
    }

    /// A trigger's level, with `none` for a trigger that's off. Turning it off remembers its level.
    func triggerLevel(_ sensor: Sensor) -> Binding<Level> {
        Binding(get: { self.settings.isEnabled(sensor) ? self.settings.level(for: sensor) : .none },
                set: { level in
                    self.update {
                        $0.enabled[sensor] = level != .none
                        if level != .none { $0.levels[sensor] = level }
                    }
                })
    }
}

/// "Allowed", or a button to allow Accessibility.
struct AccessibilityStatus: View {
    let granted: Bool

    var body: some View {
        if granted {
            Pill(text: "Allowed", tint: Theme.Tint.ok)
        } else {
            Button("Allow…") { AccessibilityPermission.openSettings() }.buttonStyle(.borderedProminent)
        }
    }
}

/// The app icon at `size`, with the icon grid's transparent margin trimmed so it lines up with text.
struct AppIconView: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: IconArt.appIconImage(size: size))
            .frame(width: size, height: size)
            .padding(-size * IconArt.insetRatio)
    }
}

extension Level {
    var title: String {
        switch self {
        case .full: "Critical"
        case .gentle: "Warn"
        case .none: "Off"
        }
    }

    var symbol: String? {
        switch self {
        case .full: "light.beacon.max.fill"
        case .gentle: "bell.fill"
        case .none: nil
        }
    }
}

extension PausePreset {
    var buttonTitle: String {
        switch self {
        case .fifteenMinutes: "15 minutes"
        case .oneHour: "1 hour"
        case .untilTomorrow: "Until tomorrow"
        }
    }

    var menuTitle: String {
        switch self {
        case .fifteenMinutes: "Pause for 15 Minutes"
        case .oneHour: "Pause for 1 Hour"
        case .untilTomorrow: "Pause Until Tomorrow"
        }
    }
}
