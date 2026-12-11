import Foundation
import Testing
@testable import PeepShowCore

private let t0 = Date(timeIntervalSince1970: 1000)
private let ardia = "com.ardia.browser|1"

// James: hide the private window and kill its sound, instantly.
@Test func hidePlanTargetsTheNewWindows() {
    var s = Settings.defaults
    s.styles[.full]?.action = .hideWindows
    let d = Decision(level: .full, reasons: [zoomShare], privateWindows: [safariPrivate])
    let plan = PrivateWindowActions.plan(decision: d, previous: .quiet, settings: s)
    #expect(plan?.action == .hideWindows && plan?.windows == [safariPrivate])
}

@Test func hideActionSurvivesTheStore() throws {
    var s = Settings.defaults
    s.styles[.full]?.action = .hideWindows
    s.styles[.gentle]?.escalation = .hideWindows
    #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)) == s)
}

@Test func windowCountsUntilItIsReallyMinimised() {
    var h = HiddenWindows()
    h.hide(ardia, now: t0)
    #expect(h.update(ardia, minimized: false, now: t0 + 0.2) == .open)
    #expect(h.update(ardia, minimized: true, now: t0 + 1) == .hidden)
    #expect(h.update(ardia, minimized: true, now: t0 + 3600) == .hidden)
}

@Test func broughtBackWindowCountsAgain() {
    var h = HiddenWindows()
    h.hide(ardia, now: t0)
    _ = h.update(ardia, minimized: true, now: t0 + 1)
    #expect(h.update(ardia, minimized: false, now: t0 + 60) == .restored)
    #expect(h.update(ardia, minimized: false, now: t0 + 61) == .open)
    #expect(!h.hasAny(bundleID: "com.ardia.browser"))
}

@Test func windowThatWontMinimiseStaysOpen() {
    var h = HiddenWindows()
    h.hide(ardia, now: t0)
    #expect(h.update(ardia, minimized: false, now: t0 + 10) == .open)
    #expect(!h.isTracking(ardia))
}

@Test func windowTheyMinimisedThemselvesStillCounts() {
    var h = HiddenWindows()
    #expect(h.update(ardia, minimized: true, now: t0) == .open)
}

@Test func closedWindowsAreForgottenPerApp() {
    var h = HiddenWindows()
    h.hide(ardia, now: t0)
    h.hide("com.apple.Safari|9", now: t0)
    h.keep([], bundleID: "com.ardia.browser")
    #expect(!h.isTracking(ardia) && h.isTracking("com.apple.Safari|9"))
}

@Test func onlyScriptableBrowsersAreSilenced() {
    #expect(BrowserSoundScript.script(for: "com.ardia.browser")?.contains("incognito of w is true") == true)
    #expect(BrowserSoundScript.script(for: "com.google.Chrome")?.contains("mode of w is \"incognito\"") == true)
    #expect(BrowserSoundScript.script(for: "com.apple.Safari") == nil)
}
