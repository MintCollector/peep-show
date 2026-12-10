import PeepShowCore
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Pane {
            PaneHeader(title: "General", subtitle: "Startup, pausing and permissions.")

            Card {
                SettingRow(title: "Accessibility", detail: "Lets Peep Show read browser window titles. Nothing is stored or sent.") {
                    IconTile(symbol: "hand.raised.fill", tint: .blue, size: 34)
                } trailing: {
                    AccessibilityStatus(granted: model.accessibilityGranted)
                }
            }

            Card {
                SwitchRow(title: "Start at login",
                          detail: model.loginItemProblem ?? "Peep Show starts quietly in the menu bar.",
                          isOn: model.startAtLoginBinding,
                          detailTint: model.loginItemProblem == nil ? .secondary : Theme.Tint.attention)
            }

            Card {
                SettingRow(title: "Panic shortcut",
                           detail: model.hotKeyProblem ?? "Closes every private window at once, from any app.",
                           detailTint: model.hotKeyProblem == nil ? .secondary : Theme.Tint.attention) {
                    ShortcutRecorder(model: model).disabled(!model.settings.panicHotkey)
                    SettingSwitch(title: "Panic shortcut", isOn: model.binding(\.panicHotkey))
                }
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Pause")
                Card {
                    if let until = model.settings.pauseEnd(now: Date()) {
                        HStack {
                            Image(systemName: "pause.circle.fill").font(.title2).foregroundStyle(.secondary)
                            Text("Paused until \(until.formatted(date: .abbreviated, time: .shortened))").font(.headline)
                            Spacer()
                            Button("Resume Now") { model.pause(until: nil) }.buttonStyle(.borderedProminent)
                        }
                    } else {
                        Text("No warnings for a while. Detection keeps running.").font(.callout).foregroundStyle(.secondary)
                        HStack(spacing: Theme.Space.s) {
                            ForEach(PausePreset.allCases, id: \.self) { preset in
                                Button(preset.buttonTitle) { model.pause(until: preset.until(from: Date())) }
                            }
                        }
                        .controlSize(.large)
                    }
                }
            }
        }
    }
}
