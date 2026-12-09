import Foundation
import Testing
@testable import PeepShowCore

// Final review, issue 1: the warning must come back by itself when a pause ends.
@Test func pauseEndIsReportedOnlyWhileInTheFuture() {
    var s = Settings.defaults
    s.pausedUntil = now.addingTimeInterval(900)
    #expect(s.pauseEnd(now: now) == now.addingTimeInterval(900))
    #expect(s.pauseEnd(now: now.addingTimeInterval(901)) == nil)
    s.pausedUntil = nil
    #expect(s.pauseEnd(now: now) == nil)
}

// Issue 2: a dismissed window that moves display (or whose key is stable) stays dismissed.
@Test func dismissedWindowMovedToAnotherDisplayStaysDismissed() {
    var e = WarningEngine()
    #expect(e.evaluate(snap([zoomShare], [safariPrivate]), settings: .defaults, now: now).level == .full)
    e.dismiss()
    let moved = PrivateWindow(bundleID: safariPrivate.bundleID, appName: "Safari", windowKey: safariPrivate.windowKey, displayID: 2)
    #expect(e.evaluate(snap([zoomShare], [moved]), settings: .defaults, now: now).level == .none)
}

@Test func newWindowAfterDismissStillWarns() {
    var e = WarningEngine()
    _ = e.evaluate(snap([zoomShare], [safariPrivate]), settings: .defaults, now: now)
    e.dismiss()
    #expect(e.evaluate(snap([zoomShare], [safariPrivate, arcPrivate]), settings: .defaults, now: now).level == .full)
}

// Issue 3: history from before this boot, or before Control Center last started, is not seeded.
@Test func seedStartsAtTheLatestOfBootControlCenterAndOneDay() {
    let boot = now.addingTimeInterval(-3600)
    let cc = now.addingTimeInterval(-600)
    #expect(SeedWindow.start(boot: boot, controlCenterLaunch: cc, now: now) == cc)
    #expect(SeedWindow.start(boot: boot, controlCenterLaunch: nil, now: now) == boot)
    #expect(SeedWindow.start(boot: now.addingTimeInterval(-9 * 86_400), controlCenterLaunch: nil, now: now)
        == now.addingTimeInterval(-86_400))
}

// Issue 7: a stream that keeps dying backs off; one that ran a while starts over.
@Test func restartBackoffDoublesAndResets() {
    var b = RestartBackoff()
    #expect(b.next(ranFor: 0) == 2)
    #expect(b.next(ranFor: 0.1) == 4)
    #expect(b.next(ranFor: 0.1) == 8)
    for _ in 0..<10 { _ = b.next(ranFor: 0) }
    #expect(b.next(ranFor: 0) == 60)
    #expect(b.next(ranFor: 30) == 2)
}

// Issue 8: when screen detection is degraded a share may be live, so the icon stays idle.
@Test func iconStaysIdleWhileScreenDetectionDegraded() {
    var s = snap([teamsMic], [safariPrivate])
    s.screenDetectionDegraded = true
    var e = WarningEngine()
    let d = e.evaluate(s, settings: .defaults, now: now)
    #expect(MenuIconState.from(d, s) == .idle)
}

// Issue 9: generic title endings don't apply to browsers whose private marker is known.
@Test func safariPageTitleEndingInPrivateBrowsingIsNotPrivate() {
    let m = PrivateWindowMatcher.defaultMarkers
    #expect(!PrivateWindowMatcher.isPrivate(title: "Why I Always Use Private Browsing", identifier: "SafariWindow-1",
                                            bundleID: "com.apple.Safari", markers: m))
    #expect(PrivateWindowMatcher.isPrivate(title: "Start Page, Private Browsing", identifier: nil,
                                           bundleID: "com.apple.Safari", markers: m))
    #expect(PrivateWindowMatcher.isPrivate(title: "Mozilla Firefox Private Browsing", identifier: nil,
                                           bundleID: "org.mozilla.firefox", markers: m))
}

@Test func markersWithoutSkipListDecodeFromOldSettings() throws {
    let old = #"{"field":"title","match":"suffix","text":" - Private"}"#
    let m = try JSONDecoder().decode(WindowMarker.self, from: Data(old.utf8))
    #expect(m.skipApps.isEmpty && m.text == " - Private")
}

// Issue 10: the shared display is the one captured when the share began; a second display
// seen during the share means "can't tell".
@Test func shareFilterLocksToFirstDisplayOfTheShare() {
    var r = ScreenShareReducer()
    r.filter(ShareFilter(displayID: 3, shareAll: true))
    r.attributions([Attribution(sensor: .screen, app: "us.zoom.xos")])
    #expect(r.state.shareFilter?.displayID == 3)
    r.filter(ShareFilter(displayID: 3, shareAll: true))
    #expect(r.state.shareFilter?.displayID == 3)
    r.filter(ShareFilter(displayID: 1, shareAll: true))
    #expect(r.state.shareFilter == nil)
    r.filter(ShareFilter(displayID: 3, shareAll: true))
    #expect(r.state.shareFilter == nil)
}

@Test func shareEndingClearsTheFilterAndAudio() {
    var r = ScreenShareReducer()
    r.attributions([Attribution(sensor: .screen, app: "us.zoom.xos")])
    r.filter(ShareFilter(displayID: 3, shareAll: false))
    r.audio(true)
    #expect(r.state.shareFilter?.displayID == 3 && r.state.shareAudio == true)
    r.attributions([])
    #expect(r.state.shareFilter == nil && r.state.shareAudio == nil && r.state.attributions.isEmpty)
    r.attributions([Attribution(sensor: .screen, app: "us.zoom.xos")])
    #expect(r.state.shareFilter == nil)
}

@Test func seedFillsOnlyWhatLiveLinesHaveNot() {
    var r = ScreenShareReducer()
    r.seed(attributions: [Attribution(sensor: .screen, app: "us.zoom.xos")],
           filter: ShareFilter(displayID: 2, shareAll: true), audio: false)
    #expect(r.state.shareFilter?.displayID == 2 && r.state.shareAudio == false)
    var idle = ScreenShareReducer()
    idle.seed(attributions: [], filter: ShareFilter(displayID: 2, shareAll: true), audio: true)
    #expect(idle.state.shareFilter == nil && idle.state.shareAudio == nil)
}

// Re-graded minor: Bluetooth or USB speakers aren't headphones; only devices with a mic are.
@Test func audioRouteNeedsAMicToCountAsHeadphones() {
    #expect(AudioRouteRules.route(transport: .bluetooth, builtInSource: nil, hasMic: true) == .headphones)
    #expect(AudioRouteRules.route(transport: .bluetooth, builtInSource: nil, hasMic: false) == .unknown)
    #expect(AudioRouteRules.route(transport: .usb, builtInSource: nil, hasMic: false) == .unknown)
    #expect(AudioRouteRules.route(transport: .usb, builtInSource: nil, hasMic: true) == .headphones)
    #expect(AudioRouteRules.route(transport: .builtIn, builtInSource: "hdpn", hasMic: true) == .headphones)
    #expect(AudioRouteRules.route(transport: .builtIn, builtInSource: "ispk", hasMic: true) == .speakers)
    #expect(AudioRouteRules.route(transport: .display, builtInSource: nil, hasMic: false) == .speakers)
}

// Re-graded minor: streams left behind by a crashed or killed Peep Show are found at launch.
@Test func orphanStreamsAreOnlyOursWithNoParent() {
    let ps = """
      15451     1 /usr/bin/log stream --style compact --predicate process == "ControlCenter" AND x
      23028 23024 /usr/bin/log stream --style compact --predicate process == "ControlCenter" AND x
        900     1 /usr/bin/log stream --predicate subsystem == "other"
        901     1 /usr/sbin/cfprefsd agent
    """
    #expect(OrphanStreams.pids(psOutput: ps, predicates: [#"process == "ControlCenter" AND x"#]) == [15451])
}
