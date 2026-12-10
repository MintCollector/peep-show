import AppKit
import PeepShowCore
import SwiftUI

struct WarningPane: View {
    @ObservedObject var model: AppModel
    @State private var editing: Level = .full

    private func actionDetail(_ a: PrivateWindowAction) -> String {
        switch a {
        case .none: "The banner only."
        case .closeWindows: "Closes the private window. The app’s other windows stay."
        case .quitApp: "Kills the whole app at once, like pkill -9. Normal windows go too."
        }
    }

    private var style: Binding<WarningStyle> {
        Binding(get: { model.settings.style(for: editing) },
                set: { v in model.update { $0.styles[editing] = v } })
    }

    private var sounds: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return names.map { ($0 as NSString).deletingPathExtension }.sorted()
    }

    var body: some View {
        Pane {
            PaneHeader(title: "Warning", subtitle: "How each level looks and sounds. Screen shares never see it.")

            Picker("Level", selection: $editing) {
                Text("Full alarm").tag(Level.full)
                Text("Gentle").tag(Level.gentle)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 300)

            StylePreview(style: style.wrappedValue)

            Card {
                HStack {
                    Text("Text").font(.headline)
                    Spacer()
                    TextField(WarningStyle.defaultText, text: style.text)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 300)
                }
                Divider()
                HStack {
                    Text("Colour").font(.headline)
                    Spacer()
                    ForEach(BannerColor.allCases, id: \.self) { c in
                        Button { style.wrappedValue.color = c } label: {
                            Circle().fill(c.swiftUI).frame(width: 24, height: 24)
                                .overlay(Circle().strokeBorder(.primary, lineWidth: style.wrappedValue.color == c ? 2.5 : 0).padding(-4))
                        }
                        .buttonStyle(.plain).help(c.title).padding(.horizontal, 4)
                    }
                }
                Divider()
                HStack {
                    Text("Size").font(.headline)
                    Spacer()
                    Picker("Size", selection: style.size) {
                        Text("Medium").tag(BannerSize.medium)
                        Text("Large").tag(BannerSize.large)
                        Text("Full width").tag(BannerSize.fullWidth)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
                }
                Divider()
                HStack {
                    Text("Position").font(.headline)
                    Spacer()
                    Picker("Position", selection: style.position) {
                        Text("Top").tag(BannerPosition.top)
                        Text("Top right").tag(BannerPosition.topRight)
                        Text("Centre").tag(BannerPosition.center)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
                }
                Divider()
                SwitchRow(title: "Flash", detail: "The banner pulses so it’s hard to miss.", isOn: style.flash)
                Divider()
                SwitchRow(title: "Sound or buzz", detail: "Alert when this level appears, using the settings below.", isOn: style.alert)
                Divider()
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Private window").font(.headline)
                        Text(actionDetail(style.wrappedValue.action)).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Private window", selection: style.action) {
                        Text("Leave open").tag(PrivateWindowAction.none)
                        Text("Close it").tag(PrivateWindowAction.closeWindows)
                        Text("Kill the app").tag(PrivateWindowAction.quitApp)
                    }
                    .labelsHidden().frame(maxWidth: 180)
                }
                Divider()
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("If ignored").font(.headline)
                        Text(style.wrappedValue.escalation == .none
                             ? "Nothing more happens while the banner shows."
                             : "If the banner is still up after \(style.wrappedValue.escalateAfter) s, this happens.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if style.wrappedValue.escalation != .none {
                        Stepper("\(style.wrappedValue.escalateAfter) s", value: style.escalateAfter, in: 5...120, step: 5)
                            .fixedSize()
                    }
                    Picker("If ignored", selection: style.escalation) {
                        Text("Do nothing").tag(PrivateWindowAction.none)
                        Text("Close it").tag(PrivateWindowAction.closeWindows)
                        Text("Kill the app").tag(PrivateWindowAction.quitApp)
                    }
                    .labelsHidden().frame(maxWidth: 180)
                }
                HStack {
                    Spacer()
                    Button("Test \(editing == .full ? "Full Alarm" : "Gentle")") { model.testWarning(level: editing) }
                        .buttonStyle(.borderedProminent).tint(style.wrappedValue.color.swiftUI)
                }
            }

            SectionLabel(text: "Sound and buzz")
            Card {
                SwitchRow(title: "Sound", detail: "Only through headphones, and never while a share may carry your sound.",
                          isOn: model.binding(\.soundEnabled))
                if model.settings.soundEnabled {
                    HStack {
                        Picker("Sound", selection: model.binding(\.soundName)) {
                            ForEach(sounds, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 220)
                        Button { NSSound(named: NSSound.Name(model.settings.soundName))?.play() } label: {
                            Image(systemName: "play.circle.fill").font(.title2)
                        }
                        .buttonStyle(.borderless)
                        .help("Play")
                    }
                }
                Divider()
                SwitchRow(title: "Trackpad buzz", detail: "Used when sound isn’t safe.", isOn: model.binding(\.hapticEnabled))
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Apps that can see hidden windows")
                Card {
                    Text("If one of these is sharing, the banner moves to a screen that isn’t shared, or the menu opens instead.")
                        .font(.callout).foregroundStyle(.secondary)
                    AppList(items: model.settings.leakyApps.filter { $0 != "vnc" },
                            onChange: { list in model.update { $0.leakyApps = list + ($0.leakyApps.contains("vnc") ? ["vnc"] : []) } },
                            emptyText: "None known yet.")
                    Divider()
                    SwitchRow(title: "Apple Screen Sharing", detail: "Treat remote control as able to see the banner.",
                              isOn: Binding(
                        get: { model.settings.leakyApps.contains("vnc") },
                        set: { on in model.update { s in
                            s.leakyApps.removeAll { $0 == "vnc" }
                            if on { s.leakyApps.append("vnc") }
                        } }))
                }
            }

        }
    }

}

/// A mini screen with the banner drawn as it will appear.
private struct StylePreview: View {
    let style: WarningStyle
    @State private var dim = false

    private var width: CGFloat {
        switch style.size {
        case .medium: 0.4
        case .large: 0.62
        case .fullWidth: 0.94
        }
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width * width
            let h: CGFloat = style.size == .medium ? 26 : 38
            let x: CGFloat = switch style.position {
            case .top, .center: (g.size.width - w) / 2
            case .topRight: g.size.width - w - 10
            }
            let y: CGFloat = style.position == .center ? (g.size.height - h) / 2 : 10
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color.indigo.opacity(0.35), Color.purple.opacity(0.25)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(style.color.swiftUI)
                    .overlay(HStack(spacing: 6) {
                        Image(nsImage: IconArt.appIconImage(size: style.size == .medium ? 20 : 26))
                        Text(style.displayText).fontWeight(.heavy).lineLimit(1)
                    }.font(.system(size: style.size == .medium ? 10 : 13)).foregroundStyle(.white))
                    .frame(width: w, height: h)
                    .opacity(style.flash && dim ? 0.55 : 1)
                    .offset(x: x, y: y)
            }
        }
        .frame(height: 150)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true }
        }
    }
}
