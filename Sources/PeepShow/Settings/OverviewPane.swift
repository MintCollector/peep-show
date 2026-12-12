import PeepShowCore
import SwiftUI

struct OverviewPane: View {
    @ObservedObject var model: AppModel

    private let columns = [GridItem(.flexible(), spacing: Theme.Space.m), GridItem(.flexible(), spacing: Theme.Space.m)]

    var body: some View {
        let status = OverallStatus(model: model)
        Pane {
            HStack(spacing: Theme.Space.l) {
                Image(systemName: status.symbol)
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(status.tint)
                    .symbolRenderingMode(.hierarchical)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(status.text).font(.largeTitle.weight(.bold))
                    Text(status.detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }

            if !model.missing.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SectionLabel(text: "Missing permissions")
                    Card {
                        ForEach(model.missing, id: \.self) { permission in
                            SettingRow(title: permission.title, detail: permission.detail) {
                                IconTile(symbol: permission.symbol, tint: Theme.Tint.missing, size: 32)
                            } trailing: {
                                Button("Allow…") { model.allow(permission) }.buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Right now")
                LazyVGrid(columns: columns, spacing: Theme.Space.m) {
                    ForEach(Sensor.allCases, id: \.self) { sensor in
                        SensorCard(model: model, sensor: sensor, live: model.snapshot.live.filter { $0.sensor == sensor },
                                   enabled: model.settings.isEnabled(sensor))
                    }
                    PrivateCard(count: model.snapshot.privateWindows.count)
                }
            }

            Card {
                SettingRow(title: "Try the warning", detail: "Shows the banner for 5 seconds. Screen shares never see it.") {
                    IconTile(symbol: "exclamationmark.triangle.fill", tint: Theme.Brand.red, size: 32)
                } trailing: {
                    Button("Test Warning") { model.testWarning() }
                        .buttonStyle(.borderedProminent).tint(Theme.Brand.red).controlSize(.large)
                }
            }
            if model.snapshot.screenDetectionDegraded {
                Label("Screen detection is degraded. Camera and mic still work.", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Theme.Tint.attention)
            }
        }
    }
}

private struct SensorCard: View {
    let model: AppModel
    let sensor: Sensor
    let live: [LiveSensor]
    let enabled: Bool

    var body: some View {
        Card {
            HStack(alignment: .top) {
                IconTile(symbol: sensor.symbol, tint: enabled ? sensor.tint : .gray, size: 30)
                Spacer()
                if !enabled { Pill(text: "Not watched", tint: Theme.Tint.off) }
                else if live.isEmpty { Pill(text: "Off", tint: Theme.Tint.off) }
                else { Pill(text: "Live", tint: sensor.tint, filled: true) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(sensor.title).font(.headline)
                Text(live.isEmpty ? "Not in use" : live.map { Describe.appName($0.app) }.joined(separator: ", "))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            // Turned on and off in Triggers.
            LevelPicker(model: model, sensor: sensor).disabled(!enabled)
        }
    }
}

private struct PrivateCard: View {
    let count: Int

    var body: some View {
        Card {
            HStack(alignment: .top) {
                IconTile(symbol: "eye.slash.fill", tint: count > 0 ? Theme.Brand.red : .gray, size: 30)
                Spacer()
                Pill(text: count > 0 ? "\(count) open" : "None", tint: count > 0 ? Theme.Brand.red : Theme.Tint.off, filled: count > 0)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Private windows").font(.headline)
                Text(count > 0 ? "Close them before your call." : "No private windows open")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
