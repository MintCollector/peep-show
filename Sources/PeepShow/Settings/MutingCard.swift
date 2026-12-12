import PeepShowCore
import PeepShowSystem
import SwiftUI

/// What Hide can mute, narrowest first, and the permissions each needs, asked for here ahead of
/// time so nothing pops up in a call.
struct MutingCard: View {
    @State private var browsers: [String] = []
    @State private var states: [String: SoundSetup.Browser] = [:]
    @State private var wholeBrowser = SoundSetup.wholeBrowser

    private var toAsk: [String] { browsers.filter { states[$0] == .notAsked } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "Muting a hidden window")
            Card {
                Text("Peep Show mutes as little as it can: the private tabs, else the whole browser, else the whole Mac.")
                    .font(.callout).foregroundStyle(.secondary)
                SettingRow(title: "Private tabs",
                           detail: "A call in a normal window keeps its sound. macOS asks once for each browser, and only while it’s open.") {
                    if toAsk.isEmpty {
                        Button("Check Again", action: refresh)
                    } else {
                        Button("Allow…") { toAsk.forEach { check($0, ask: true) } }.buttonStyle(.borderedProminent)
                    }
                }
                VStack(spacing: Theme.Space.s) {
                    ForEach(browsers, id: \.self) { id in
                        HStack(spacing: Theme.Space.s) {
                            Image(nsImage: AppIcons.icon(for: id)).resizable().interpolation(.high).frame(width: 20, height: 20)
                            Text(Describe.appName(id))
                            Spacer()
                            status(states[id])
                        }
                    }
                }
                .padding(.leading, Theme.Space.m)
                if states.values.contains(.javaScriptOff) {
                    Text("Where JavaScript is off, turn on Allow JavaScript from Apple Events in that browser: View > Developer, or Settings > Developer in Safari. Any app you let control the browser can then run code in its pages.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                SettingRow(title: "Whole browser",
                           detail: "Works with every browser. Needs System Audio Recording, but Peep Show only silences the sound; it never records it.") {
                    switch wholeBrowser {
                    case .allowed: Pill(text: "Ready", tint: Theme.Tint.ok)
                    case .denied: Button("Open Settings…") { SoundSetup.openAudioSettings() }
                    default:
                        Button("Allow…") {
                            SoundSetup.askWholeBrowser { DispatchQueue.main.async { MainActor.assumeIsolated { refresh() } } }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                Divider()
                SettingRow(title: "Whole Mac", detail: "The last resort. You won’t hear your call either, until you turn the sound back on.") {
                    Pill(text: "Ready", tint: Theme.Tint.ok)
                }
            }
        }
        .onAppear(perform: refresh)
        // Back from System Settings or a browser's menu: see what changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    @ViewBuilder private func status(_ state: SoundSetup.Browser?) -> some View {
        switch state {
        case nil: ProgressView().controlSize(.small)
        case .ready: Pill(text: "Ready", tint: Theme.Tint.ok)
        case .notOpen: Pill(text: "Open it first", tint: Theme.Tint.off)
        case .noAnswer: Pill(text: "No answer, check again", tint: Theme.Tint.attention)
        case .noPage: Pill(text: "Open a web page in it", tint: Theme.Tint.off)
        case .notAsked: Pill(text: "Not allowed yet", tint: Theme.Tint.attention)
        case .javaScriptOff: Pill(text: "JavaScript is off", tint: Theme.Tint.attention)
        case .unsupported: Pill(text: "Mutes the whole browser", tint: Theme.Tint.off)
        case .denied: Button("Open Settings…") { SoundSetup.openAutomationSettings() }.controlSize(.small)
        }
    }

    private func refresh() {
        wholeBrowser = SoundSetup.wholeBrowser
        browsers = SoundSetup.browsers
        for id in browsers { check(id, ask: false) }
    }

    private func check(_ id: String, ask: Bool) {
        SoundSetup.check(id, ask: ask) { state in
            DispatchQueue.main.async { MainActor.assumeIsolated { states[id] = state } }
        }
    }
}
