import AppKit
import PeepShowCore
import SwiftUI

/// The Settings window. Kept out of screen shares: it lists private-window settings.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Peep Show Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.sharingType = .none
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            TriggersPane(model: model).tabItem { Label("Triggers", systemImage: "video") }
            AppsPane(model: model).tabItem { Label("Apps", systemImage: "macwindow") }
            WarningPane(model: model).tabItem { Label("Warning", systemImage: "exclamationmark.triangle") }
            GeneralPane(model: model).tabItem { Label("General", systemImage: "gearshape") }
        }
        .padding(20)
        .frame(width: 560, height: 520)
    }
}

extension AppModel {
    /// A binding to one setting that saves on every change.
    func binding<T>(_ path: WritableKeyPath<PeepShowCore.Settings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: path] }, set: { v in self.update { $0[keyPath: path] = v } })
    }
}

extension Sensor {
    var title: String {
        switch self {
        case .camera: "Camera"
        case .mic: "Microphone"
        case .screen: "Screen sharing or recording"
        case .vnc: "Apple Screen Sharing (remote control)"
        }
    }
}

/// A list of apps stored as bundle ids, with Add (pick an app) and Remove.
struct AppListEditor: View {
    let items: [String]
    let onChange: ([String]) -> Void
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            List(items, id: \.self, selection: $selection) { id in
                Text(Describe.appName(id)).help(id)
            }
            .frame(minHeight: 90)
            HStack {
                Button { add() } label: { Image(systemName: "plus") }
                Button {
                    if let s = selection { onChange(items.filter { $0 != s }) }
                } label: { Image(systemName: "minus") }
                    .disabled(selection == nil)
            }
            .buttonStyle(.borderless)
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
