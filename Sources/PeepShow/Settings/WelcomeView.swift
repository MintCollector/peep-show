import AppKit
import PeepShowCore
import PeepShowSystem
import SwiftUI

/// Shown once, on first launch: what Peep Show does and the two things to set up.
@MainActor
final class WelcomeWindow {
    private var window: NSWindow?
    private let model: AppModel
    static let shownKey = "welcomeShown"

    init(model: AppModel) { self.model = model }

    static var needed: Bool { !UserDefaults.standard.bool(forKey: shownKey) }

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(model: model) { [weak self] in
                UserDefaults.standard.set(true, forKey: Self.shownKey)
                self?.window?.close()
            }))
            w.title = "Welcome to Peep Show"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.sharingType = .none
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            HStack(spacing: Theme.Space.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.Brand.red, Theme.Brand.redDeep], startPoint: .top, endPoint: .bottom))
                    Image(systemName: "eye.slash.fill").font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Peep Show").font(.title.weight(.bold))
                    Text("A private window open while you’re on a call or sharing? You’ll know first.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            VStack(spacing: Theme.Space.m) {
                step(1, "Allow Accessibility", "So Peep Show can read browser window titles. Nothing is stored or sent.",
                     done: model.accessibilityGranted) {
                    if model.accessibilityGranted { Pill(text: "Allowed", tint: Theme.Tint.ok) }
                    else { Button("Allow…") { AccessibilityPermission.openSettings() }.buttonStyle(.borderedProminent) }
                }
                step(2, "Start at login", "Peep Show sits quietly in the menu bar.", done: model.settings.startAtLogin) {
                    Toggle("", isOn: Binding(get: { model.settings.startAtLogin }, set: { model.setStartAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
                step(3, "See the warning", "Only you see it. Screen shares and recordings don’t.", done: false) {
                    Button("Test Warning") { model.testWarning() }
                }
            }

            HStack {
                Text("Change anything later in Settings.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction).controlSize(.large)
            }
        }
        .padding(32)
        .frame(width: 580)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func step(_ n: Int, _ title: String, _ detail: String, done: Bool,
                      @ViewBuilder control: () -> some View) -> some View {
        Card {
            HStack(spacing: Theme.Space.m) {
                ZStack {
                    Circle().fill(done ? Theme.Tint.ok : Color.secondary.opacity(0.2))
                    if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }
                    else { Text("\(n)").font(.system(size: 13, weight: .bold)) }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                control()
            }
        }
    }
}
