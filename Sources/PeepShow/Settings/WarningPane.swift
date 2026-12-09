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
        Form {
            Section("Banner") {
                Picker("Size", selection: model.binding(\.bannerSize)) {
                    Text("Medium").tag(BannerSize.medium)
                    Text("Large").tag(BannerSize.large)
                    Text("Full width").tag(BannerSize.fullWidth)
                }
                Toggle("Flash", isOn: model.binding(\.flash))
                Button("Test Warning") { model.testWarning() }
            }
            Section {
                Toggle("Play a sound", isOn: model.binding(\.soundEnabled))
                Picker("Sound", selection: model.binding(\.soundName)) {
                    ForEach(sounds, id: \.self) { Text($0).tag($0) }
                }
                .disabled(!model.settings.soundEnabled)
                Toggle("Buzz the trackpad", isOn: model.binding(\.hapticEnabled))
            } header: {
                Text("Full alarm")
            } footer: {
                Text("Sound plays only through headphones, and never while a screen share may carry your computer’s sound. Otherwise the trackpad buzzes.")
                    .foregroundStyle(.secondary)
            }
            Section {
                AppListEditor(items: model.settings.leakyApps.filter { $0 != "vnc" }) { list in
                    model.update { $0.leakyApps = list + ($0.leakyApps.contains("vnc") ? ["vnc"] : []) }
                }
                Toggle("Apple Screen Sharing", isOn: Binding(
                    get: { model.settings.leakyApps.contains("vnc") },
                    set: { on in model.update { s in
                        s.leakyApps.removeAll { $0 == "vnc" }
                        if on { s.leakyApps.append("vnc") }
                    } }))
            } header: {
                Text("Apps that can see hidden windows")
            } footer: {
                Text("When one of these is sharing, the banner moves to a screen that isn’t shared, or the menu opens instead.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
