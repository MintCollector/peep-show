import Foundation
import Testing
@testable import PeepShowCore

// Accessibility switched off: Peep Show is blind, and says so (but never during a share).
@Test func iconShowsBlindWithoutAccessibility() {
    let s = snap([], [])
    #expect(MenuIconState.from(.quiet, s, canSee: false) == .blind)
    #expect(MenuIconState.from(.quiet, s, canSee: true) == .idle)
    let sharing = snap([zoomShare], [])
    #expect(MenuIconState.from(.quiet, sharing, canSee: false) == .idle)
}

// Panic hotkey: on by default.
@Test func panicHotkeyIsOnByDefault() {
    #expect(Settings.defaults.panicHotkey)
}

// Escalation: act on a warning left showing too long.
@Test func escalationIsOffByDefault() {
    #expect(Settings.defaults.style(for: .full).escalation == .none)
    #expect(Settings.defaults.style(for: .full).escalateAfter == 15)
}

@Test func escalationIsDueOnlyAfterItsDelay() {
    var style = WarningStyle.full
    style.escalation = .closeWindows
    style.escalateAfter = 15
    let shown = now
    #expect(Escalation.due(shownSince: shown, now: now.addingTimeInterval(14), style: style) == nil)
    #expect(Escalation.due(shownSince: shown, now: now.addingTimeInterval(15), style: style) == .closeWindows)
    #expect(Escalation.due(shownSince: nil, now: now.addingTimeInterval(60), style: style) == nil)
    style.escalation = .none
    #expect(Escalation.due(shownSince: shown, now: now.addingTimeInterval(60), style: style) == nil)
}

@Test func stylesSavedBeforeEscalationLoad() throws {
    let old = #"{"color":"red","size":"large","position":"top","flash":false,"alert":true}"#
    let style = try JSONDecoder().decode(WarningStyle.self, from: Data(old.utf8))
    #expect(style.escalation == .none && style.escalateAfter == 15)
}

// Review leftover: a multi-byte character split across two pipe reads stays whole.
@Test func lineBufferKeepsSplitUTF8Whole() {
    var b = LineBuffer()
    let bytes = Array("café ✓\n".utf8)
    let cut = bytes.firstIndex(of: 0xE2)! + 1 // inside the ✓
    #expect(b.append(Data(bytes[..<cut])).isEmpty)
    #expect(b.append(Data(bytes[cut...])) == ["café ✓"])
}

// Review leftover: when some apps are ignored, an unnamed camera waits briefly for its app's
// name, so an ignored app doesn't flash a banner.
@Test func unnamedCameraWaitsForItsNameWhenAppsAreIgnored() {
    let on = now
    #expect(CameraSensor.live(on: true, since: on, attributions: [], ignoredApps: ["com.apple.PhotoBooth"],
                              now: on.addingTimeInterval(0.5)).isEmpty)
    #expect(CameraSensor.live(on: true, since: on, attributions: [], ignoredApps: ["com.apple.PhotoBooth"],
                              now: on.addingTimeInterval(2)) == [LiveSensor(sensor: .camera, app: nil)])
    #expect(CameraSensor.live(on: true, since: on, attributions: [], ignoredApps: [],
                              now: on) == [LiveSensor(sensor: .camera, app: nil)])
    let named = [Attribution(sensor: .camera, app: "us.zoom.xos")]
    #expect(CameraSensor.live(on: true, since: on, attributions: named, ignoredApps: ["x"], now: on)
        == [LiveSensor(sensor: .camera, app: "us.zoom.xos")])
    #expect(CameraSensor.live(on: false, since: nil, attributions: named, ignoredApps: [], now: on).isEmpty)
}
