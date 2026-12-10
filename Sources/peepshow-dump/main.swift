import Foundation
import PeepShowCore
import PeepShowSystem

// Prints live state for manual checks: `peepshow-dump --watch`.
setvbuf(stdout, nil, _IOLBF, 0)

/// The same inputs and rules as the app, so the last field is what the app would decide.
final class Dump: @unchecked Sendable {
    let lock = NSLock()
    let settings = SettingsStore().settings
    var inputs = SensorInputs()
    var route: AudioRoute = .unknown

    func update(_ change: (Dump) -> Void) {
        lock.lock()
        change(self)
        let now = Date()
        let s = inputs.screen
        let snapshot = inputs.snapshot(settings: settings, now: now)
        var engine = WarningEngine()
        let decision = engine.evaluate(snapshot, settings: settings, now: now)
        let dots: [String] = s.attributions.map { "\($0.sensor):\($0.app)" }
        let live: [String] = snapshot.live.map { "\($0.sensor):\($0.app ?? "?")" }
        let windows: [String] = inputs.privateWindows.map { "\($0.appName)@\($0.displayID.map(String.init) ?? "?")" }
        let display: String = s.shareFilter.map { "\($0.displayID) shareAll=\($0.shareAll)" } ?? "-"
        let fields: [String] = [
            ISO8601DateFormatter().string(from: now),
            "camera=\(inputs.cameraSince == nil ? "off" : "on")", "route=\(route)",
            "dots=[\(dots.joined(separator: ", "))]", "display=\(display)",
            "audio=\(s.shareAudio.map(String.init) ?? "-")", "degraded=\(s.degraded)",
            "live=[\(live.joined(separator: ", "))]", "private=[\(windows.joined(separator: ", "))]",
            "level=\(decision.level)",
        ]
        let line = fields.joined(separator: " ")
        lock.unlock()
        print(line)
    }
}

let dump = Dump()
let camera = CameraMonitor { on in dump.update { $0.inputs.cameraSince = on ? Date() : nil } }
let mic = MicMonitor { live in dump.update { $0.inputs.mic = live } }
let route = AudioRouteMonitor { r in dump.update { $0.route = r } }
let screen = ScreenShareMonitor { s in dump.update { $0.inputs.screen = s } }
let vnc = VNCMonitor { on in dump.update { $0.inputs.vnc = on } }
screen.start()
vnc.start()
if let pid = ProcessInfo.processInfo.environment["PEEPSHOW_PRINT_LOG_PID"], pid == "1" {
    DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
        print("log-pid=\(screen.controlCenterStream?.pid ?? 0)")
    }
}
print("accessibility=\(AccessibilityPermission.isGranted)")
let scanner = PrivateWindowScanner(settings: dump.settings) { w in dump.update { $0.inputs.privateWindows = w } }
scanner.start()
camera.start()
mic.start()
route.start()

if CommandLine.arguments.contains("--watch") {
    RunLoop.main.run()
} else {
    RunLoop.main.run(until: Date().addingTimeInterval(6))
}
