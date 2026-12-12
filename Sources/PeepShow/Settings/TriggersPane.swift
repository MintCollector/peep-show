import PeepShowCore
import SwiftUI

/// The first page: how things stand now, how loud each trigger is, and what the two levels do.
struct TriggersPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Pane {
            StatusHeader(status: OverallStatus(model: model))
            if !model.missing.isEmpty { MissingPermissions(model: model) }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "When a private window is open and this is on")
                Card {
                    ForEach(Sensor.allCases, id: \.self) { sensor in
                        if sensor != Sensor.allCases.first { Divider() }
                        TriggerRow(model: model, sensor: sensor)
                    }
                }
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "What you’ll get")
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    ForEach([Level.gentle, .full], id: \.self) { LevelCard(model: model, level: $0) }
                }
                .fixedSize(horizontal: false, vertical: true)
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

private struct StatusHeader: View {
    let status: OverallStatus

    var body: some View {
        HStack(spacing: Theme.Space.l) {
            Image(systemName: status.symbol)
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(status.tint)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.text).font(.title.weight(.bold))
                Text(status.detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

private struct MissingPermissions: View {
    @ObservedObject var model: AppModel

    var body: some View {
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
}

/// One trigger: whether it's live now, and how loud it is.
private struct TriggerRow: View {
    @ObservedObject var model: AppModel
    let sensor: Sensor

    var body: some View {
        let live = model.snapshot.live.filter { $0.sensor == sensor }
        HStack(spacing: Theme.Space.m) {
            IconTile(symbol: sensor.symbol, tint: model.settings.isEnabled(sensor) ? sensor.tint : .gray, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(sensor.title).font(.headline)
                if live.isEmpty {
                    Text(sensor.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.Tint.ok).frame(width: 7, height: 7)
                        Text("On now: " + live.map { Describe.appName($0.app) }.joined(separator: ", "))
                            .font(.callout.weight(.medium)).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: Theme.Space.m)
            LevelControl(model: model, label: sensor.title, selection: model.triggerLevel(sensor))
        }
    }
}

/// What a level looks like and does, from its own settings.
private struct LevelCard: View {
    @ObservedObject var model: AppModel
    let level: Level

    private var lines: [(symbol: String, text: String)] {
        let style = model.settings.style(for: level)
        let place = switch model.settings.look(for: level) {
        case .card: "Card in the corner"
        case .capsule: "Bar at the top"
        case .alert: "Alert in the middle"
        case .bold: "Solid banner"
        }
        var lines = [(symbol: "macwindow", text: place),
                     (symbol: style.alert ? "speaker.wave.2.fill" : "speaker.slash.fill", text: style.alert ? "Sound or buzz" : "Silent")]
        if let does = Self.describe(style.action) { lines.append((symbol: "eye.slash.fill", text: does)) }
        if let does = Self.describe(style.escalation) {
            lines.append((symbol: "timer", text: "\(does) after \(style.escalateAfter) s"))
        }
        return lines
    }

    private static func describe(_ action: PrivateWindowAction) -> String? {
        switch action {
        case .none: nil
        case .hideWindows: "Hides and mutes it"
        case .closeWindows: "Closes the window"
        case .quitApp: "Kills the app"
        }
    }

    var body: some View {
        let tint = model.tint(for: level)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                if let symbol = level.symbol { IconTile(symbol: symbol, tint: tint, size: 24) }
                Text(level.title).font(.headline)
                Spacer()
                Button("Test") { model.testWarning(level: level) }
            }
            StylePreview(style: model.settings.style(for: level), look: model.settings.look(for: level), height: 96)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(lines, id: \.text) { line in
                    Label { Text(line.text) } icon: { Image(systemName: line.symbol).foregroundStyle(tint).frame(width: 18) }
                        .font(.callout)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tint.opacity(level == .full ? 0.12 : 0.07), in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .strokeBorder(tint.opacity(level == .full ? 0.8 : 0.35), lineWidth: level == .full ? 2 : 1))
    }
}
