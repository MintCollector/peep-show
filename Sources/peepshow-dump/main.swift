import Foundation
import PeepShowCore
import PeepShowSystem

// Prints live state for manual checks: `peepshow-dump --watch`.
setvbuf(stdout, nil, _IOLBF, 0)

final class Dump: @unchecked Sendable {
    let lock = NSLock()
    var camera = false
    var mic: [LiveSensor] = []
    var route: AudioRoute = .unknown
    var screen = ScreenShareState()
    var vnc = false
    var privateWindows: [PrivateWindow] = []

    func update(_ change: (Dump) -> Void) {
        lock.lock()
        change(self)
        let apps = mic.map { $0.app ?? "?" }.joined(separator: ", ")
        let line = "\(ISO8601DateFormatter().string(from: Date())) camera=\(camera ? "on" : "off") mic=[\(apps)] route=\(route) " +
            "dots=[\(screen.attributions.map { "\($0.sensor):\($0.app)" }.joined(separator: ", "))] " +
            "display=\(screen.shareFilter.map { "\($0.displayID) shareAll=\($0.shareAll)" } ?? "-") " +
            "audio=\(screen.shareAudio.map(String.init) ?? "-") degraded=\(screen.degraded) vnc=\(vnc) " +
            "private=[\(privateWindows.map { "\($0.appName)@\($0.displayID.map(String.init) ?? "?")" }.joined(separator: ", "))]"
        lock.unlock()
        print(line)
    }
}

let dump = Dump()
let camera = CameraMonitor { on in dump.update { $0.camera = on } }
let mic = MicMonitor { live in dump.update { $0.mic = live } }
let route = AudioRouteMonitor { r in dump.update { $0.route = r } }
let screen = ScreenShareMonitor { s in dump.update { $0.screen = s } }
let vnc = VNCMonitor { on in dump.update { $0.vnc = on } }
screen.start()
vnc.start()
if let pid = ProcessInfo.processInfo.environment["PEEPSHOW_PRINT_LOG_PID"], pid == "1" {
    DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
        print("log-pid=\(screen.controlCenterStream?.pid ?? 0)")
    }
}
print("accessibility=\(AccessibilityPermission.isGranted)")
let scanner = PrivateWindowScanner(settings: SettingsStore().settings) { w in dump.update { $0.privateWindows = w } }
scanner.start()
camera.start()
mic.start()
route.start()

if CommandLine.arguments.contains("--watch") {
    RunLoop.main.run()
} else {
    RunLoop.main.run(until: Date().addingTimeInterval(6))
}
