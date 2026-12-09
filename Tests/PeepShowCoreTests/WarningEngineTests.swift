import Foundation
import Testing
@testable import PeepShowCore

private func level(_ s: Snapshot, _ settings: Settings = .defaults, at t: Date = now) -> Level {
    var e = WarningEngine()
    return e.evaluate(s, settings: settings, now: t).level
}

@Test func screenShareWithPrivateWindowIsFull() {
    #expect(level(snap([zoomShare], [safariPrivate])) == .full)
}

@Test func micOnlyIsGentle() {
    #expect(level(snap([teamsMic], [safariPrivate])) == .gentle)
}

@Test func highestLevelWins() {
    #expect(level(snap([teamsMic, zoomShare], [safariPrivate])) == .full)
}

@Test func privateWindowAloneIsQuiet() {
    #expect(level(snap([], [safariPrivate])) == .none)
}

@Test func liveSensorAloneIsQuiet() {
    #expect(level(snap([zoomShare], [])) == .none)
}

@Test func disabledSensorDoesNotCount() {
    var s = Settings.defaults
    s.enabled[.mic] = false
    #expect(level(snap([teamsMic], [safariPrivate]), s) == .none)
}

@Test func ignoredAppDoesNotCount() {
    var s = Settings.defaults
    s.ignoredApps = ["com.apple.PhotoBooth"]
    #expect(level(snap([boothCam], [safariPrivate]), s) == .none)
}

@Test func pauseSilencesUntilItEnds() {
    var s = Settings.defaults
    s.pausedUntil = now.addingTimeInterval(3600)
    #expect(level(snap([zoomShare], [safariPrivate]), s) == .none)
    s.pausedUntil = now.addingTimeInterval(-3600)
    #expect(level(snap([zoomShare], [safariPrivate]), s) == .full)
}

@Test func decisionCarriesReasonsAndWindows() {
    var e = WarningEngine()
    let d = e.evaluate(snap([zoomShare], [safariPrivate]), settings: .defaults, now: now)
    #expect(d.reasons == [zoomShare] && d.privateWindows == [safariPrivate])
}

@Test func dismissHidesUntilSomethingNewAppears() {
    var e = WarningEngine()
    let both = snap([zoomShare], [safariPrivate, arcPrivate])
    #expect(e.evaluate(both, settings: .defaults, now: now).level == .full)
    e.dismiss()
    #expect(e.evaluate(both, settings: .defaults, now: now).level == .none)
    // A window closing doesn't bring it back.
    #expect(e.evaluate(snap([zoomShare], [safariPrivate]), settings: .defaults, now: now).level == .none)
    // A new private window does.
    let third = PrivateWindow(bundleID: "com.apple.Safari", appName: "Safari", windowKey: "SafariWindow-C", displayID: 1)
    #expect(e.evaluate(snap([zoomShare], [safariPrivate, third]), settings: .defaults, now: now).level == .full)
}

@Test func dismissThenNewTriggerShowsAgain() {
    var e = WarningEngine()
    _ = e.evaluate(snap([zoomShare], [safariPrivate]), settings: .defaults, now: now)
    e.dismiss()
    #expect(e.evaluate(snap([zoomShare, boothCam], [safariPrivate]), settings: .defaults, now: now).level == .full)
}

@Test func dismissClearsOnceTheSituationEnds() {
    var e = WarningEngine()
    let s = snap([zoomShare], [safariPrivate])
    _ = e.evaluate(s, settings: .defaults, now: now)
    e.dismiss()
    #expect(e.evaluate(snap([], [safariPrivate]), settings: .defaults, now: now).level == .none)
    #expect(e.evaluate(s, settings: .defaults, now: now).level == .full)
}
