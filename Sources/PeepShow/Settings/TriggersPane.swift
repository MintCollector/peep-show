import PeepShowCore
import SwiftUI

struct TriggersPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Pane {
            PaneHeader(title: "Triggers", subtitle: "Warn when a private window is open and any of these is on.")
            VStack(spacing: Theme.Space.m) {
                ForEach(Sensor.allCases, id: \.self) { sensor in TriggerCard(model: model, sensor: sensor) }
            }
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Ignore these apps")
                Card {
                    AppList(items: model.settings.ignoredApps, onChange: { list in model.update { $0.ignoredApps = list } },
                            emptyText: "Every app counts. Add one whose camera or mic use isn’t a meeting, like a voice memo app.")
                }
            }
        }
    }
}

private struct TriggerCard: View {
    @ObservedObject var model: AppModel
    let sensor: Sensor

    private var enabled: Binding<Bool> {
        Binding(get: { model.settings.isEnabled(sensor) }, set: { v in model.update { $0.enabled[sensor] = v } })
    }

    private var level: Binding<Level> {
        Binding(get: { model.settings.level(for: sensor) }, set: { v in model.update { $0.levels[sensor] = v } })
    }

    var body: some View {
        Card {
            SettingRow(title: sensor.title, detail: sensor.detail) {
                IconTile(symbol: sensor.symbol, tint: sensor.tint, size: 34)
            } trailing: {
                SettingSwitch(title: sensor.title, isOn: enabled)
            }
            if enabled.wrappedValue {
                Picker("Warning", selection: level) {
                    ForEach([Level.full, .gentle], id: \.self) { level in
                        Text("\(level.title) (\(model.settings.style(for: level).color.title))").tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)
                .padding(.leading, 46)
            }
        }
    }
}
