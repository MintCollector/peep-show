import AppKit
import PeepShowCore
import SwiftUI

/// Two picks on top, what to change and for which level, then a line, then only the options. What
/// both levels share sits in its own card.
struct AlertsPane: View {
    enum Tab: String, CaseIterable {
        case appearance, sound, actions, exceptions

        var title: String { rawValue.capitalized }

        var symbol: String {
            switch self {
            case .appearance: "paintbrush.fill"
            case .sound: "speaker.wave.2.fill"
            case .actions: "bolt.fill"
            case .exceptions: "hand.thumbsup.fill"
            }
        }
    }

    @ObservedObject var model: AppModel
    @State private var tab: Tab
    @State private var level: Level

    init(model: AppModel, tab: Tab = .appearance, level: Level = .gentle) {
        self.model = model
        _tab = State(initialValue: tab)
        _level = State(initialValue: level)
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            Divider()
            Pane {
                switch tab {
                case .appearance: Card { appearance }
                case .sound:
                    Card { levelSound }
                    shared("For both levels") { sharedSound }
                case .actions: Card { actions }
                case .exceptions: exceptions
                }
            }
            // Each tab starts at its top.
            .id(tab)
        }
    }

    /// Everything you pick, above the line. It doesn't scroll, so the level plainly holds for every tab.
    private var top: some View {
        let both = tab == .exceptions
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            PaneHeader(title: "Alerts", subtitle: "What happens when Peep Show warns you. Screen shares never see it.")
            TabStrip(selection: $tab)
            HStack {
                LevelControl(model: model, label: "Level", levels: [.gentle, .full], selection: $level)
                    .disabled(both).opacity(both ? 0.4 : 1).saturation(both ? 0 : 1)
                Spacer()
                if both {
                    Text("Exceptions cover both levels").font(.callout).foregroundStyle(.secondary)
                } else {
                    Button("Test \(level.title)") { model.testWarning(level: level) }
                }
            }
            .frame(height: 28)
        }
        .padding(.horizontal, 32)
        .padding(.top, 28)
        .padding(.bottom, Theme.Space.l)
        .frame(maxWidth: Theme.Layout.content)
        .frame(maxWidth: .infinity)
    }

    // MARK: Cards

    private func shared(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: title)
            Card { content() }
        }
    }

    // MARK: Appearance

    @ViewBuilder private var appearance: some View {
        StylePreview(style: style.wrappedValue, look: look.wrappedValue)
        LabeledRow(title: "Look") {
            Picker("Look", selection: look) {
                Text("Card").tag(BannerLook.card)
                Text("Capsule").tag(BannerLook.capsule)
                Text("Alert").tag(BannerLook.alert)
                Text("Bold").tag(BannerLook.bold)
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
        }
        Divider()
        LabeledRow(title: "Text") {
            TextField(WarningStyle.defaultText, text: style.text)
                .textFieldStyle(.roundedBorder).frame(maxWidth: 300)
        }
        Divider()
        LabeledRow(title: "Colour") {
            ForEach(BannerColor.allCases, id: \.self) { c in
                Button { style.wrappedValue.color = c } label: {
                    Circle().fill(c.swiftUI).frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(.primary, lineWidth: style.wrappedValue.color == c ? 2.5 : 0).padding(-4))
                }
                .buttonStyle(.plain).help(c.title).padding(.horizontal, 4)
            }
        }
        if look.wrappedValue.usesSizeAndPosition {
            Divider()
            LabeledRow(title: "Size") {
                Picker("Size", selection: style.size) {
                    Text("Medium").tag(BannerSize.medium)
                    Text("Large").tag(BannerSize.large)
                    Text("Full width").tag(BannerSize.fullWidth)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
            }
            Divider()
            LabeledRow(title: "Position") {
                Picker("Position", selection: style.position) {
                    Text("Top").tag(BannerPosition.top)
                    Text("Top right").tag(BannerPosition.topRight)
                    Text("Centre").tag(BannerPosition.center)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
            }
        }
        Divider()
        SwitchRow(title: "Flash",
                  detail: look.wrappedValue == .bold ? "The banner pulses so it’s hard to miss." : "The live dot and icons pulse so they’re hard to miss.",
                  isOn: style.flash)
    }

    // MARK: Sound

    private var levelSound: some View {
        SwitchRow(title: "Sound or buzz", detail: style.wrappedValue.alert ? "You’ll hear or feel it when this level appears." : "This level appears silently.",
                  isOn: style.alert)
    }

    @ViewBuilder private var sharedSound: some View {
        SwitchRow(title: "Sound", detail: "Only through headphones, and never while a share may carry your sound.",
                  isOn: model.binding(\.soundEnabled))
        if model.settings.soundEnabled {
            HStack {
                Picker("Sound", selection: model.binding(\.soundName)) {
                    ForEach(Self.sounds, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: 220)
                Button { Alerts.fire(.sound, soundName: model.settings.soundName) } label: {
                    Image(systemName: "play.circle.fill").font(.title2)
                }
                .buttonStyle(.borderless)
                .help("Play")
            }
        }
        Divider()
        SwitchRow(title: "Trackpad buzz", detail: "Used when sound isn’t safe.", isOn: model.binding(\.hapticEnabled))
    }

    // MARK: Actions

    @ViewBuilder private var actions: some View {
        SettingRow(title: "Right away", detail: actionDetail(style.wrappedValue.action)) {
            actionPicker("Private window", none: "Leave open", selection: style.action)
        }
        Divider()
        SettingRow(title: "If ignored",
                   detail: style.wrappedValue.escalation == .none
                       ? "Nothing more happens while the banner shows."
                       : "If the banner is still up after \(style.wrappedValue.escalateAfter) s, this happens.") {
            if style.wrappedValue.escalation != .none {
                Stepper("\(style.wrappedValue.escalateAfter) s", value: style.escalateAfter, in: 5...120, step: 5)
                    .fixedSize()
            }
            actionPicker("If ignored", none: "Do nothing", selection: style.escalation)
        }
    }

    // MARK: Exceptions

    @ViewBuilder private var exceptions: some View {
        shared("Never warn for these apps") {
            AppList(items: model.settings.ignoredApps, onChange: { list in model.update { $0.ignoredApps = list } },
                    emptyText: "Every app counts. Add one whose camera or mic use isn’t a meeting, like a voice memo app.")
        }
        shared("Apps that can see hidden windows") {
            Text("If one of these is sharing, the banner moves to a screen that isn’t shared, or the menu opens instead.")
                .font(.callout).foregroundStyle(.secondary)
            AppList(items: model.settings.leakyAppIDs,
                    onChange: { list in model.update { $0.leakyAppIDs = list } },
                    emptyText: "None known yet.")
            Divider()
            SwitchRow(title: "Apple Screen Sharing", detail: "Treat remote control as able to see the banner.",
                      isOn: model.binding(\.vncLeaky))
        }
    }

    // MARK: Bindings

    private var style: Binding<WarningStyle> {
        Binding(get: { model.settings.style(for: level) },
                set: { v in model.update { $0.styles[level] = v } })
    }

    private var look: Binding<BannerLook> {
        Binding(get: { model.settings.look(for: level) },
                set: { v in model.update { $0.styles[level] = { var st = $0.style(for: level); st.look = v; return st }($0) } })
    }

    private func actionDetail(_ a: PrivateWindowAction) -> String {
        switch a {
        case .none: "Shows the banner and leaves the window alone."
        case .hideWindows: "The private window vanishes and goes quiet at once. Nothing closes."
        case .closeWindows: "Closes the private window. The app’s other windows stay."
        case .quitApp: "Kills the whole app at once, like pkill -9. Normal windows go too."
        }
    }

    private func actionPicker(_ title: String, none: String, selection: Binding<PrivateWindowAction>) -> some View {
        Picker(title, selection: selection) {
            Text(none).tag(PrivateWindowAction.none)
            Text("Hide and mute").tag(PrivateWindowAction.hideWindows)
            Text("Close it").tag(PrivateWindowAction.closeWindows)
            Text("Kill the app").tag(PrivateWindowAction.quitApp)
        }
        .labelsHidden().frame(maxWidth: 180)
    }

    private static let sounds: [String] = {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return names.map { ($0 as NSString).deletingPathExtension }.sorted()
    }()
}

/// The page's tabs: an icon over a name. Neutral, so the level below is
/// the only coloured choice.
private struct TabStrip: View {
    @Binding var selection: AlertsPane.Tab

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(AlertsPane.Tab.allCases, id: \.self) { tab in
                let chosen = tab == selection
                Button { selection = tab } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.system(size: 17)).frame(height: 20)
                        Text(tab.title).font(.callout.weight(chosen ? .semibold : .regular))
                    }
                    .foregroundStyle(chosen ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Space.s)
                    .background(chosen ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// A mini screen with the banner drawn as it will appear.
struct StylePreview: View {
    let style: WarningStyle
    let look: BannerLook
    var height: CGFloat = 150

    private var width: CGFloat {
        switch style.size {
        case .medium: 0.4
        case .large: 0.62
        case .fullWidth: 0.94
        }
    }

    var body: some View {
        if look == .bold { bold } else { apple }
    }

    /// A small sketch of an Apple-style look, where it sits on screen.
    private var apple: some View {
        let accent = style.color.swiftUI
        return ZStack(alignment: look == .card ? .topTrailing : look == .capsule ? .top : .center) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color.indigo.opacity(0.35), Color.purple.opacity(0.25)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Group {
                switch look {
                case .capsule:
                    HStack(spacing: 6) {
                        Circle().fill(accent).frame(width: 6, height: 6)
                        Text(style.displayText).fontWeight(.semibold).foregroundStyle(.white).lineLimit(1)
                        Spacer(minLength: 4)
                        Capsule().fill(accent).frame(width: 38, height: 12)
                    }
                    .padding(.horizontal, 10).frame(width: 260, height: 24)
                    .background(Capsule().fill(.black.opacity(0.88)))
                case .alert:
                    VStack(spacing: 5) {
                        Image(nsImage: IconArt.appIconImage(size: 22))
                        Text(style.displayText).fontWeight(.bold).lineLimit(1)
                        RoundedRectangle(cornerRadius: 3).fill(accent).frame(height: 12)
                    }
                    .padding(10).frame(width: 140)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.regularMaterial))
                default:
                    HStack(spacing: 6) {
                        Image(nsImage: IconArt.appIconImage(size: 20))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Circle().fill(accent).frame(width: 5, height: 5)
                                Text(style.displayText).fontWeight(.semibold).lineLimit(1)
                            }
                            HStack { Spacer(); RoundedRectangle(cornerRadius: 3).fill(accent).frame(width: 40, height: 10) }
                        }
                    }
                    .padding(8).frame(width: 200)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.regularMaterial))
                }
            }
            .font(.system(size: 10))
            .flashing(style.flash)
            .padding(10)
        }
        .frame(height: height)
    }

    private var bold: some View {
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
                    .flashing(style.flash)
                    .offset(x: x, y: y)
            }
        }
        .frame(height: height)
    }
}
