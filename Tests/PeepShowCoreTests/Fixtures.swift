import Foundation
@testable import PeepShowCore

let zoomShare = LiveSensor(sensor: .screen, app: "us.zoom.xos")
let teamsMic = LiveSensor(sensor: .mic, app: "com.microsoft.teams2")
let boothCam = LiveSensor(sensor: .camera, app: "com.apple.PhotoBooth")
let vncLive = LiveSensor(sensor: .vnc, app: nil)
let safariPrivate = PrivateWindow(bundleID: "com.apple.Safari", appName: "Safari", windowKey: "SafariWindow-A", displayID: 1)
let arcPrivate = PrivateWindow(bundleID: "company.thebrowser.Browser", appName: "Arc", windowKey: "bigIncognitoBrowserWindow-B", displayID: 3)
let now = Date(timeIntervalSince1970: 1_800_000_000)

func snap(_ live: [LiveSensor], _ windows: [PrivateWindow], filter: ShareFilter? = nil, audio: Bool? = nil) -> Snapshot {
    Snapshot(live: live, privateWindows: windows, shareFilter: filter, shareAudio: audio, screenDetectionDegraded: false)
}
