import PeepShowCore
import SwiftUI

struct BrowsersPane: View {
    @ObservedObject var model: AppModel
    @State private var advanced = false

    var body: some View {
        Pane {
            PaneHeader(title: "Browsers", subtitle: "Where Peep Show looks for private windows.")
            Card {
                AppList(items: model.settings.watchedApps, showInstalled: true,
                        onChange: { list in model.update { $0.watchedApps = list } })
            }
            Card {
                SwitchRow(title: "Check every app",
                          detail: "Catches browsers not on the list. May warn about documents with “Incognito” in the title.",
                          isOn: model.binding(\.scanAllApps))
            }
            DisclosureGroup(isExpanded: $advanced) {
                Card {
                    Text("A window is private when its title or ID matches one of these. Title words only count at the end, so a page called “Incognito mode explained” doesn’t.")
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(Array(model.settings.markers.enumerated()), id: \.offset) { i, marker in
                        // Index checks: a row can be asked for its value after another was removed.
                        MarkerRow(marker: Binding(get: { model.settings.markers.indices.contains(i) ? model.settings.markers[i] : marker },
                                                  set: { v in model.update { if $0.markers.indices.contains(i) { $0.markers[i] = v } } }),
                                  remove: { model.update { if $0.markers.indices.contains(i) { $0.markers.remove(at: i) } } })
                    }
                    HStack {
                        Button { model.update { $0.markers.append(WindowMarker(field: .title, match: .suffix, text: "")) } }
                            label: { Label("Add Marker", systemImage: "plus") }
                        Spacer()
                        Button("Restore Defaults") { model.update { $0.markers = PrivateWindowMatcher.defaultMarkers } }
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.top, Theme.Space.s)
            } label: {
                Text("Advanced: window markers").font(.headline)
            }
        }
    }
}

private struct MarkerRow: View {
    @Binding var marker: WindowMarker
    let remove: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Picker("", selection: $marker.field) {
                Text("Title").tag(WindowMarker.Field.title)
                Text("ID").tag(WindowMarker.Field.identifier)
            }
            .labelsHidden().frame(width: 80)
            Picker("", selection: $marker.match) {
                Text("ends with").tag(WindowMarker.Match.suffix)
                Text("contains").tag(WindowMarker.Match.contains)
            }
            .labelsHidden().frame(width: 110)
            TextField("Text", text: $marker.text).textFieldStyle(.roundedBorder).font(.body.monospaced())
            Button(action: remove) { Image(systemName: "minus.circle.fill") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
        }
    }
}
