import AppKit
import PeepShowCore
import SwiftUI

/// Shown once, on first launch: what Peep Show does and what to set up.
@MainActor
final class WelcomeWindow {
    private var window: NSWindow?
    private let model: AppModel
    static let shownKey = "welcomeShown"

    init(model: AppModel) { self.model = model }

    static var needed: Bool { !UserDefaults.standard.bool(forKey: shownKey) }

    func show() {
        let w = window ?? NSWindow.hiddenFromShares(
            NSHostingController(rootView: WelcomeView(model: model) { [weak self] in
                UserDefaults.standard.set(true, forKey: Self.shownKey)
                self?.window?.close()
            }),
            title: "Welcome to Peep Show", style: [.titled, .closable, .fullSizeContentView])
        window = w
        w.bringToFront()
    }
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            HStack(spacing: Theme.Space.m) {
                AppIconView(size: 72)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Peep Show").font(.title.weight(.bold))
                    Text("A private window open while you’re on a call or sharing? You’ll know first.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            VStack(spacing: Theme.Space.m) {
                step(1, "Allow Accessibility", "So Peep Show can read browser window titles. Nothing is stored or sent.",
                     done: model.accessibilityGranted) {
                    AccessibilityStatus(granted: model.accessibilityGranted)
                }
                step(2, "Allow System Audio Recording", "So hiding a window mutes only its browser, not your whole Mac. Nothing is recorded.",
                     done: !model.missing.contains(.audioCapture)) {
                    if model.missing.contains(.audioCapture) {
                        Button("Allow…") { model.allow(.audioCapture) }.buttonStyle(.borderedProminent)
                    } else {
                        Pill(text: "Allowed", tint: Theme.Tint.ok)
                    }
                }
                step(3, "Start at login", "Peep Show sits quietly in the menu bar.", done: model.settings.startAtLogin) {
                    SettingSwitch(title: "Start at login", isOn: model.startAtLoginBinding)
                }
                step(4, "See the warning", "Only you see it. Screen shares and recordings don’t.", done: false) {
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
            SettingRow(title: title, detail: detail) {
                ZStack {
                    Circle().fill(done ? Theme.Tint.ok : Color.secondary.opacity(0.2))
                    if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }
                    else { Text("\(n)").font(.system(size: 13, weight: .bold)) }
                }
                .frame(width: 26, height: 26)
            } trailing: {
                control()
            }
        }
    }
}
