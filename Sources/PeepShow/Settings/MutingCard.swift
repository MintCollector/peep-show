import PeepShowCore
import PeepShowSystem
import SwiftUI

/// One permission lets Hide silence any browser, asked for here ahead of time so nothing pops up in
/// a call. Muting only the private tabs takes set-up in each browser, so it's optional and folded.
struct MutingCard: View {
    @State private var browsers: [String] = []
    @State private var states: [String: SoundSetup.Browser] = [:]
    @State private var wholeBrowser = SoundSetup.wholeBrowser

    @State private var showTabs = false

    private var wholeBrowserDetail: String {
        wholeBrowser == .allowed
            ? "Hiding a window silences its browser, whichever one it is. Everything else keeps its sound."
            : "Until you allow this, hiding a window mutes your whole Mac. One click covers every browser. macOS calls it System Audio Recording, but nothing is recorded."
    }

    private var toAsk: [String] { browsers.filter { states[$0] == .notAsked } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(text: "Muting a hidden window")
            Card {
                SettingRow(title: "Mute only the browser", detail: wholeBrowserDetail) {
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
                DisclosureGroup(isExpanded: $showTabs) { privateTabs.padding(.top, Theme.Space.s) } label: {
                    Text("Optional: mute only the private tabs").font(.headline)
                }
            }
        }
        .onAppear(perform: refresh)
        // Back from System Settings or a browser's menu: see what changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    /// Extra set-up for each browser, worth it only for calls held in the browser itself.
    @ViewBuilder private var privateTabs: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SettingRow(title: "For calls in the same browser",
                       detail: "Keeps the sound of a call in a normal window. macOS asks once for each browser, and only while it’s open.") {
                if toAsk.isEmpty {
                    Button("Check Again", action: refresh)
                } else {
                    Button("Allow…") { toAsk.forEach { check($0, ask: true) } }
                }
            }
            ForEach(browsers, id: \.self) { id in
                HStack(spacing: Theme.Space.s) {
                    Image(nsImage: AppIcons.icon(for: id)).resizable().interpolation(.high).frame(width: 20, height: 20)
                    Text(Describe.appName(id))
                    Spacer()
                    status(states[id])
                }
            }
            if states.values.contains(.javaScriptOff) {
                Text("Where JavaScript is off, turn on Allow JavaScript from Apple Events in that browser: View > Developer, or Settings > Developer in Safari. Any app you let control the browser can then run code in its pages.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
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
