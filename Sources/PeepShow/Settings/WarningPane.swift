import AppKit
import PeepShowCore
import SwiftUI

struct WarningPane: View {
    @ObservedObject var model: AppModel

    private var sounds: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return names.map { ($0 as NSString).deletingPathExtension }.sorted()
    }

    var body: some View {
        Pane {
            PaneHeader(title: "Warning", subtitle: "How the banner looks and sounds. Screen shares never see it.")

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(text: "Banner size")
                HStack(spacing: Theme.Space.m) {
                    ForEach(BannerSize.allCases, id: \.self) { size in
                        SizeChoice(size: size, selected: model.settings.bannerSize == size) {
                            model.update { $0.bannerSize = size }
                        }
                    }
                }
            }

            Card {
                SwitchRow(title: "Flash", detail: "The full alarm pulses so it’s hard to miss.", isOn: model.binding(\.flash))
                Divider()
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

            HStack {
                Spacer()
                Button("Test Warning") { model.testWarning() }
                    .buttonStyle(.borderedProminent).tint(Theme.Brand.red).controlSize(.large)
            }
        }
    }

}

/// A mini screen with the banner drawn at that size.
private struct SizeChoice: View {
    let size: BannerSize
    let selected: Bool
    let pick: () -> Void

    private var title: String {
        switch size {
        case .medium: "Medium"
        case .large: "Large"
        case .fullWidth: "Full width"
        }
    }

    private var width: CGFloat {
        switch size {
        case .medium: 0.45
        case .large: 0.7
        case .fullWidth: 0.94
        }
    }

    var body: some View {
        Button(action: pick) {
            VStack(spacing: Theme.Space.s) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [Color.indigo.opacity(0.35), Color.purple.opacity(0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Theme.Brand.red)
                            .frame(width: g.size.width * width, height: size == .medium ? 14 : 20)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 10)
                    }
                }
                .frame(height: 96)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 3 : 1))
                Text(title).font(.callout.weight(selected ? .semibold : .regular))
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}
