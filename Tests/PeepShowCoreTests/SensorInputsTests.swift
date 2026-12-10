import Foundation
import Testing
@testable import PeepShowCore

private func withIgnored(_ apps: [String]) -> Settings {
    var s = Settings.defaults
    s.ignoredApps = apps
    return s
}

@Test func inputsMergeIntoOneSnapshot() {
    let dots = [Attribution(sensor: .camera, app: "us.zoom.xos"), Attribution(sensor: .screen, app: "us.zoom.xos")]
    let inputs = SensorInputs(cameraSince: now, mic: [teamsMic], screen: ScreenShareState(attributions: dots, degraded: true),
                              vnc: true, privateWindows: [safariPrivate])
    let s = inputs.snapshot(settings: .defaults, now: now)
    #expect(s.live == [LiveSensor(sensor: .camera, app: "us.zoom.xos"), teamsMic, zoomShare, vncLive])
    #expect(s.privateWindows == [safariPrivate] && s.screenDetectionDegraded)
}

@Test func cameraOffIsNotLive() {
    let s = SensorInputs(screen: ScreenShareState(attributions: [Attribution(sensor: .camera, app: "x")]))
        .snapshot(settings: .defaults, now: now)
    #expect(s.live.isEmpty)
}

@Test func nextChangeIsTheCameraWaitOrThePauseEnd() {
    let inputs = SensorInputs(cameraSince: now)
    #expect(inputs.nextChange(settings: .defaults, now: now) == nil)
    #expect(inputs.nextChange(settings: withIgnored(["x"]), now: now) == now.addingTimeInterval(CameraSensor.grace))
    // Once the wait is over, nothing is pending.
    #expect(inputs.nextChange(settings: withIgnored(["x"]), now: now.addingTimeInterval(CameraSensor.grace)) == nil)
    var paused = withIgnored(["x"])
    paused.pausedUntil = now.addingTimeInterval(1)
    #expect(inputs.nextChange(settings: paused, now: now) == now.addingTimeInterval(1))
    // A named camera isn't waiting.
    let named = SensorInputs(cameraSince: now, screen: ScreenShareState(attributions: [Attribution(sensor: .camera, app: "y")]))
    #expect(named.nextChange(settings: withIgnored(["x"]), now: now) == nil)
}

@Test func movedWindowIsNotNew() {
    let before = Decision(level: .full, reasons: [zoomShare], privateWindows: [safariPrivate])
    let moved = PrivateWindow(bundleID: safariPrivate.bundleID, appName: safariPrivate.appName,
                              windowKey: safariPrivate.windowKey, displayID: 99)
    #expect(!Decision(level: .full, reasons: [zoomShare], privateWindows: [moved]).isNew(since: before))
    #expect(Decision(level: .full, reasons: [zoomShare], privateWindows: [moved, arcPrivate]).isNew(since: before))
    #expect(Decision(level: .full, reasons: [zoomShare, teamsMic], privateWindows: [safariPrivate]).isNew(since: before))
    #expect(before.isNew(since: .quiet))
    #expect(!Decision(level: .gentle, reasons: [zoomShare], privateWindows: [safariPrivate]).isNew(since: before))
}
