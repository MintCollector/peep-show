import PeepShowCore
import PeepShowSystem
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Start Peep Show at login", isOn: Binding(
                    get: { model.settings.startAtLogin },
                    set: { v in model.setStartAtLogin(v) }))
                if let problem = model.loginItemProblem {
                    Text(problem).foregroundStyle(.secondary)
                }
            }
            Section("Pause") {
                if let until = model.settings.pausedUntil, until > Date() {
                    HStack {
                        Text("Paused until \(until.formatted(date: .abbreviated, time: .shortened))")
                        Spacer()
                        Button("Resume") { model.pause(until: nil) }
                    }
                } else {
                    HStack {
                        Button("15 Minutes") { model.pause(until: Date().addingTimeInterval(15 * 60)) }
                        Button("1 Hour") { model.pause(until: Date().addingTimeInterval(3600)) }
                        Button("Until Tomorrow") {
                            model.pause(until: Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)))
                        }
                    }
                }
            }
            Section {
                HStack {
                    Image(systemName: model.accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(model.accessibilityGranted ? .green : .red)
                    Text("Accessibility")
                    Spacer()
                    Button("Open System Settings") { AccessibilityPermission.openSettings() }
                }
            } header: {
                Text("Permissions")
            } footer: {
                Text("Needed to see which browser windows are private.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
