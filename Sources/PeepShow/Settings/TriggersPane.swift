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
        Binding(get: { model.settings.enabled[sensor] ?? true }, set: { v in model.update { $0.enabled[sensor] = v } })
    }

    private var level: Binding<Level> {
        Binding(get: { model.settings.levels[sensor] ?? .full }, set: { v in model.update { $0.levels[sensor] = v } })
    }

    var body: some View {
        Card {
            HStack(spacing: Theme.Space.m) {
                IconTile(symbol: sensor.symbol, tint: sensor.tint, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sensor.title).font(.headline)
                    Text(sensor.detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: enabled).toggleStyle(.switch).labelsHidden()
            }
            if enabled.wrappedValue {
                Picker("Warning", selection: level) {
                    Text("Full alarm (\(model.settings.style(for: .full).color.title))").tag(Level.full)
                    Text("Gentle (\(model.settings.style(for: .gentle).color.title))").tag(Level.gentle)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)
                .padding(.leading, 46)
            }
        }
    }
}
