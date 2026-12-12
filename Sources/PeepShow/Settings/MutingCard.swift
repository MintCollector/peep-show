import PeepShowCore
import PeepShowSystem
import SwiftUI

/// What Hide can mute, narrowest first, and the permissions each needs, asked for here ahead of
/// time so nothing pops up in a call.
struct MutingCard: View {
    @State private var browsers: [String: SoundSetup.Browser] = [:]
    @State private var wholeBrowser = SoundSetup.wholeBrowser

    private let installed = BrowserSoundScript.browsers.filter(AppIcons.isInstalled)

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "Muting a hidden window")
            Card {
                Text("Peep Show mutes as little as it can: the private tabs, else the whole browser, else the whole Mac.")
                    .font(.callout).foregroundStyle(.secondary)
                ForEach(installed, id: \.self) { id in
                    SettingRow(title: "Private tabs in \(Describe.appName(id))", detail: detail(browsers[id])) { control(id) }
                    Divider()
                }
                SettingRow(title: "Whole browser",
                           detail: "Needs System Audio Recording. Peep Show only silences the sound; it never records it.") {
                    switch wholeBrowser {
                    case .allowed: Pill(text: "Ready", tint: Theme.Tint.ok)
                    case .denied: Button("Open Settings…") { SoundSetup.openAudioSettings() }
                    default: Button("Allow…") { SoundSetup.askWholeBrowser { DispatchQueue.main.async { MainActor.assumeIsolated { refresh() } } } }.buttonStyle(.borderedProminent)
                    }
                }
                Divider()
                SettingRow(title: "Whole Mac", detail: "The last resort. You won’t hear your call either, until you turn the sound back on.") {
                    Pill(text: "Ready", tint: Theme.Tint.ok)
                }
            }
        }
        .onAppear(perform: refresh)
        // Back from System Settings or the browser's menu: see what changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func detail(_ state: SoundSetup.Browser?) -> String {
        switch state {
        case nil: "Checking…"
        case .notOpen: "Open it to set this up."
        case .notAsked: "Lets Peep Show control it, only to mute private tabs."
        case .denied: "Turned off in System Settings > Privacy & Security > Automation."
        case .javaScriptOff: "In its menu bar, turn on View > Developer > Allow JavaScript from Apple Events. Any app you let control it can then run code in its pages."
        case .noPage: "Open any web page in it, then check again."
        case .ready: "Only private tabs go quiet. A call in a normal window keeps its sound."
        }
    }

    @ViewBuilder private func control(_ id: String) -> some View {
        switch browsers[id] {
        case nil: ProgressView().controlSize(.small)
        case .ready: Pill(text: "Ready", tint: Theme.Tint.ok)
        case .notAsked: Button("Allow…") { check(id, ask: true) }.buttonStyle(.borderedProminent)
        case .denied: Button("Open Settings…") { SoundSetup.openAutomationSettings() }
        case .notOpen, .javaScriptOff, .noPage: Button("Check Again") { check(id, ask: false) }
        }
    }

    private func refresh() {
        wholeBrowser = SoundSetup.wholeBrowser
        for id in installed { check(id, ask: false) }
    }

    private func check(_ id: String, ask: Bool) {
        SoundSetup.check(id, ask: ask) { state in
            DispatchQueue.main.async { MainActor.assumeIsolated { browsers[id] = state } }
        }
    }
}
