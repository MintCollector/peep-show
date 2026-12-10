import PeepShowCore
import PeepShowSystem
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Pane {
            PaneHeader(title: "General", subtitle: "Startup, pausing and permissions.")

            Card {
                HStack(spacing: Theme.Space.m) {
                    Image(nsImage: IconArt.appIconImage(size: 42)).frame(width: 42, height: 42).padding(-4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility").font(.headline)
                        Text("Lets Peep Show read browser window titles. Nothing is stored or sent.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.accessibilityGranted {
                        Pill(text: "Allowed", tint: Theme.Tint.ok)
                    } else {
                        Button("Allow…") { AccessibilityPermission.openSettings() }.buttonStyle(.borderedProminent)
                    }
                }
            }

            Card {
                SwitchRow(title: "Start at login",
                          detail: model.loginItemProblem ?? "Peep Show starts quietly in the menu bar.",
                          isOn: Binding(get: { model.settings.startAtLogin }, set: { model.setStartAtLogin($0) }),
                          detailTint: model.loginItemProblem == nil ? .secondary : Theme.Tint.attention)
            }

            Card {
                SwitchRow(title: "Panic shortcut: ⌃⌥⌘P",
                          detail: "Closes every private window at once, from any app.",
                          isOn: model.binding(\.panicHotkey))
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Pause")
                Card {
                    if let until = model.settings.pausedUntil, until > Date() {
                        HStack {
                            Image(systemName: "pause.circle.fill").font(.title2).foregroundStyle(.secondary)
                            Text("Paused until \(until.formatted(date: .abbreviated, time: .shortened))").font(.headline)
                            Spacer()
                            Button("Resume Now") { model.pause(until: nil) }.buttonStyle(.borderedProminent)
                        }
                    } else {
                        Text("No warnings for a while. Detection keeps running.").font(.callout).foregroundStyle(.secondary)
                        HStack(spacing: Theme.Space.s) {
                            Button("15 minutes") { model.pause(until: Date().addingTimeInterval(15 * 60)) }
                            Button("1 hour") { model.pause(until: Date().addingTimeInterval(3600)) }
                            Button("Until tomorrow") {
                                model.pause(until: Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)))
                            }
                        }
                        .controlSize(.large)
                    }
                }
            }
        }
    }
}
