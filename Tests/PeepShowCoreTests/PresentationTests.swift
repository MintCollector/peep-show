import Foundation
import Testing
@testable import PeepShowCore

private func decide(_ s: Snapshot) -> Decision {
    var e = WarningEngine()
    return e.evaluate(s, settings: .defaults, now: now)
}

@Test func iconStaysIdleDuringScreenShare() {
    let s = snap([zoomShare], [safariPrivate])
    #expect(MenuIconState.from(decide(s), s) == .idle)
    let v = snap([vncLive], [safariPrivate])
    #expect(MenuIconState.from(decide(v), v) == .idle)
}

@Test func iconWarnsWithoutAShare() {
    let s = snap([teamsMic], [safariPrivate])
    #expect(MenuIconState.from(decide(s), s) == .warning)
    #expect(MenuIconState.from(decide(s), s, missing: [.audioCapture]) == .warning)
}

@Test func iconShowsLiveWithoutPrivateWindow() {
    let s = snap([boothCam], [])
    #expect(MenuIconState.from(decide(s), s) == .live)
    #expect(MenuIconState.from(decide(.empty), .empty) == .idle)
}

private func output(_ level: Level, _ route: AudioRoute, _ s: Snapshot, haptic: Bool = true) -> AlertOutput {
    var settings = Settings.defaults
    settings.hapticEnabled = haptic
    return AlertOutputChooser.choose(level: level, settings: settings, route: route, snapshot: s)
}

@Test func soundOnlyInHeadphonesWhenShareAudioIsOff() {
    #expect(output(.full, .headphones, snap([teamsMic], [safariPrivate])) == .sound)
    #expect(output(.full, .headphones, snap([zoomShare], [safariPrivate], audio: nil)) == .haptic)
    #expect(output(.full, .headphones, snap([zoomShare], [safariPrivate], audio: false)) == .sound)
    #expect(output(.full, .headphones, snap([zoomShare], [safariPrivate], audio: true)) == .haptic)
}

@Test func speakersGetHapticOrNothing() {
    #expect(output(.full, .speakers, snap([teamsMic], [safariPrivate])) == .haptic)
    #expect(output(.full, .speakers, snap([teamsMic], [safariPrivate]), haptic: false) == .none)
    #expect(output(.full, .unknown, snap([teamsMic], [safariPrivate])) == .haptic)
}

@Test func gentleAndNoneAreSilent() {
    #expect(output(.gentle, .headphones, snap([teamsMic], [safariPrivate])) == .none)
    #expect(output(.none, .headphones, .empty) == .none)
}

private func place(_ s: Snapshot, leaky: [String] = [], displays: [UInt32] = [1, 3]) -> BannerPlacement {
    var settings = Settings.defaults
    settings.leakyApps = leaky
    return BannerPlacement.place(windowDisplay: decide(s).privateWindows.first?.displayID, snapshot: s, settings: settings, activeDisplays: displays, mainDisplay: 3)
}

@Test func bannerGoesWhereThePrivateWindowIs() {
    #expect(place(snap([zoomShare], [safariPrivate])) == .display(1))
    let unknown = PrivateWindow(bundleID: "x", appName: "X", windowKey: "k", displayID: nil)
    #expect(place(snap([zoomShare], [unknown])) == .display(3))
    let gone = PrivateWindow(bundleID: "x", appName: "X", windowKey: "k", displayID: 9)
    #expect(place(snap([zoomShare], [gone])) == .display(3))
}

@Test func leakyShareMovesBannerOffTheSharedDisplay() {
    let s = snap([zoomShare], [arcPrivate], filter: ShareFilter(displayID: 3, shareAll: true))
    #expect(place(s, leaky: ["us.zoom.xos"]) == .display(1))
    #expect(place(s, leaky: ["us.zoom.xos"], displays: [3]) == .menuOnly)
    #expect(place(snap([zoomShare], [arcPrivate]), leaky: ["us.zoom.xos"]) == .menuOnly)
}

@Test func leakyVNCUsesTheVncKey() {
    let s = snap([vncLive], [safariPrivate])
    #expect(place(s, leaky: ["vnc"]) == .menuOnly)
}

@Test func bannerIconOrder() {
    #expect(BannerIcons.order == [.camera, .mic, .screen, .vnc])
}

@Test func bannerLightsOnlyReasons() {
    let d = Decision(level: .full, reasons: [LiveSensor(sensor: .mic, app: "a"), LiveSensor(sensor: .mic, app: "b"),
                                             LiveSensor(sensor: .screen, app: "zoom")], privateWindows: [])
    #expect(BannerIcons.lit(d) == [.mic, .screen])
    #expect(BannerIcons.lit(.quiet).isEmpty)
}
