import PeepShowCore
import SwiftUI

struct TriggersPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Warn when a private window is open and…") {
                ForEach(Sensor.allCases, id: \.self) { sensor in
                    HStack {
                        Toggle(sensor.title, isOn: Binding(
                            get: { model.settings.enabled[sensor] ?? true },
                            set: { v in model.update { $0.enabled[sensor] = v } }))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { model.settings.levels[sensor] ?? .full },
                            set: { v in model.update { $0.levels[sensor] = v } })) {
                            Text("Full alarm").tag(Level.full)
                            Text("Gentle").tag(Level.gentle)
                        }
                        .labelsHidden()
                        .frame(width: 130)
                        .disabled(!(model.settings.enabled[sensor] ?? true))
                    }
                }
            }
            Section {
                AppListEditor(items: model.settings.ignoredApps) { list in model.update { $0.ignoredApps = list } }
            } header: {
                Text("Ignore these apps")
            } footer: {
                Text("Their camera, mic or screen use never counts as a meeting.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
