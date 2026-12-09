import PeepShowCore
import SwiftUI

struct AppsPane: View {
    @ObservedObject var model: AppModel
    @State private var showMarkers = false

    var body: some View {
        Form {
            Section {
                AppListEditor(items: model.settings.watchedApps) { list in model.update { $0.watchedApps = list } }
                Toggle("Check every app, not just these", isOn: model.binding(\.scanAllApps))
            } header: {
                Text("Look for private windows in")
            } footer: {
                Text("Checking every app can give false alarms from documents with “Incognito” in the title.")
                    .foregroundStyle(.secondary)
            }
            Section {
                DisclosureGroup("Window markers (advanced)", isExpanded: $showMarkers) {
                    ForEach(Array(model.settings.markers.enumerated()), id: \.offset) { i, _ in
                        MarkerRow(marker: Binding(
                            get: { model.settings.markers[i] },
                            set: { v in model.update { $0.markers[i] = v } }),
                            remove: { model.update { $0.markers.remove(at: i) } })
                    }
                    HStack {
                        Button("Add Marker") {
                            model.update { $0.markers.append(WindowMarker(field: .title, match: .suffix, text: "")) }
                        }
                        Button("Reset to Defaults") {
                            model.update { $0.markers = PrivateWindowMatcher.defaultMarkers }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct MarkerRow: View {
    @Binding var marker: WindowMarker
    let remove: () -> Void

    var body: some View {
        HStack {
            Picker("", selection: $marker.field) {
                Text("Title").tag(WindowMarker.Field.title)
                Text("Identifier").tag(WindowMarker.Field.identifier)
            }
            .labelsHidden().frame(width: 100)
            Picker("", selection: $marker.match) {
                Text("ends with").tag(WindowMarker.Match.suffix)
                Text("contains").tag(WindowMarker.Match.contains)
            }
            .labelsHidden().frame(width: 100)
            TextField("text", text: $marker.text)
            Button(action: remove) { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
        }
    }
}
