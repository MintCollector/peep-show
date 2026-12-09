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

    func update(_ change: (Dump) -> Void) {
        lock.lock()
        change(self)
        let apps = mic.map { $0.app ?? "?" }.joined(separator: ", ")
        let line = "\(ISO8601DateFormatter().string(from: Date())) camera=\(camera ? "on" : "off") mic=[\(apps)] route=\(route)"
        lock.unlock()
        print(line)
    }
}

let dump = Dump()
let camera = CameraMonitor { on in dump.update { $0.camera = on } }
let mic = MicMonitor { live in dump.update { $0.mic = live } }
let route = AudioRouteMonitor { r in dump.update { $0.route = r } }
camera.start()
mic.start()
route.start()

if CommandLine.arguments.contains("--watch") {
    dispatchMain()
} else {
    Thread.sleep(forTimeInterval: 1)
}
