// probe: report whether the camera, mic or screen sharing is in use right now.
// Build: swiftc -O probe/probe.swift -o build/probe
// Run:   build/probe          (one snapshot)
//        build/probe --watch  (print a line every second)

import CoreAudio
import CoreMediaIO
import CoreGraphics
import Foundation

// MARK: - Camera (CoreMediaIO)

func cmioAddr(_ sel: Int) -> CMIOObjectPropertyAddress {
    CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(sel),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
}

func cmioString(_ obj: CMIOObjectID, _ sel: Int) -> String {
    var addr = cmioAddr(sel)
    var value: Unmanaged<CFString>?
    var used: UInt32 = 0
    let size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard CMIOObjectGetPropertyData(obj, &addr, 0, nil, size, &used, &value) == 0,
          let v = value else { return "?" }
    return v.takeRetainedValue() as String
}

struct Device { let name: String; let inUse: Bool }

func cameras() -> [Device] {
    var addr = cmioAddr(kCMIOHardwarePropertyDevices)
    var size: UInt32 = 0
    let sys = CMIOObjectID(kCMIOObjectSystemObject)
    guard CMIOObjectGetPropertyDataSize(sys, &addr, 0, nil, &size) == 0 else { return [] }
    var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
    var used: UInt32 = 0
    guard CMIOObjectGetPropertyData(sys, &addr, 0, nil, size, &used, &ids) == 0 else { return [] }
    return ids.map { id in
        var a = cmioAddr(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var running: UInt32 = 0
        var u: UInt32 = 0
        CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &u, &running)
        return Device(name: cmioString(id, kCMIOObjectPropertyName), inUse: running != 0)
    }
}

// MARK: - Mic (CoreAudio)

func caAddr(_ sel: AudioObjectPropertySelector,
            _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func caIDs(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector,
           _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
    var addr = caAddr(sel, scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(obj, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &ids) == noErr else { return [] }
    return ids
}

func caUInt32(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> UInt32? {
    var addr = caAddr(sel)
    var v: UInt32 = 0
    var size = UInt32(4)
    return AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &v) == noErr ? v : nil
}

func caString(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String? {
    var addr = caAddr(sel)
    var v: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &v) == noErr, let s = v else { return nil }
    return s.takeRetainedValue() as String
}

func mics() -> [Device] {
    let sys = AudioObjectID(kAudioObjectSystemObject)
    return caIDs(sys, kAudioHardwarePropertyDevices)
        .filter { !caIDs($0, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty }
        .map { Device(name: caString($0, kAudioObjectPropertyName) ?? "?",
                      inUse: (caUInt32($0, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0) != 0) }
}

/// Apps recording from any input right now (macOS 14.4+).
func micApps() -> [String] {
    let sys = AudioObjectID(kAudioObjectSystemObject)
    return caIDs(sys, kAudioHardwarePropertyProcessObjectList).compactMap { p in
        guard (caUInt32(p, kAudioProcessPropertyIsRunningInput) ?? 0) != 0 else { return nil }
        let pid = caUInt32(p, kAudioProcessPropertyPID).map { String(Int32(bitPattern: $0)) } ?? "?"
        let bundle = caString(p, kAudioProcessPropertyBundleID) ?? ""
        let name = bundle.isEmpty ? procName(pid) : bundle
        return "\(name) (pid \(pid))"
    }
}

func procName(_ pid: String) -> String {
    guard let n = Int32(pid) else { return "?" }
    var buf = [CChar](repeating: 0, count: 256)
    return proc_name(n, &buf, 256) > 0 ? String(cString: buf) : "?"
}

// MARK: - Screen sharing

/// Control Center logs every change to the menu-bar privacy dots, by type
/// and app: "Active activity attributions changed to ["cam:com.apple.PhotoBooth",
/// "scr:System"]". Types seen: cam, mic, scr. An empty list means all off.
/// Undocumented: found by testing on macOS 27.2.1. No sudo needed.
let attributionPredicate = "process == \"ControlCenter\" AND category == \"sensor-indicators\" " +
    "AND eventMessage BEGINSWITH \"Active activity attributions changed\""

func parseAttributions(_ line: String) -> [String]? {
    guard let r = line.range(of: "changed to [") else { return nil }
    let body = line[r.upperBound...].prefix { $0 != "]" }
    return body.split(separator: "\"", omittingEmptySubsequences: false).enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element) }
}

/// Latest attributions from the log history (for a one-off snapshot).
func lastAttributions() -> [String] {
    let out = sh("/usr/bin/log show --style compact --last 1d --predicate '\(attributionPredicate)'")
    return out.split(separator: "\n").reversed().lazy.compactMap { parseAttributions(String($0)) }.first ?? []
}

/// Keeps `current` up to date from a live log stream (for --watch).
final class AttributionWatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var value: [String]
    var current: [String] { lock.lock(); defer { lock.unlock() }; return value }

    init() {
        value = lastAttributions()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["stream", "--style", "compact", "--predicate", attributionPredicate]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        var buffer = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            buffer += String(decoding: h.availableData, as: UTF8.self)
            while let nl = buffer.firstIndex(of: "\n") {
                let line = String(buffer[..<nl]); buffer.removeSubrange(...nl)
                if let a = parseAttributions(line), let self {
                    self.lock.lock(); self.value = a; self.lock.unlock()
                }
            }
        }
        try? p.run()
    }
}

/// Fallback: while any privacy dot shows, WindowServer draws it as windows
/// named "StatusIndicator". Same for camera and screen, so it can't tell which.
func indicatorWindows() -> Int {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
            as? [[String: Any]] else { return 0 }
    return list.filter {
        ($0[kCGWindowOwnerName as String] as? String) == "Window Server" &&
        ($0[kCGWindowName as String] as? String) == "StatusIndicator"
    }.count
}

func sh(_ cmd: String) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", cmd]
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    try? p.run()
    p.waitUntilExit()
    return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
}

/// Apple Screen Sharing / Remote Management: a live VNC connection on port 5900.
func vncPeers() -> [String] {
    sh("netstat -anp tcp | awk '$4 ~ /\\.5900$/ && $6 == \"ESTABLISHED\" {print $5}'")
        .split(separator: "\n").map(String.init)
}

// MARK: - Output

func snapshot(_ attributions: [String]) -> [String: Any] {
    let cams = cameras(), ms = mics()
    return [
        "camera": cams.contains { $0.inUse },
        "cameraDevices": cams.map { ["name": $0.name, "inUse": $0.inUse] },
        "mic": ms.contains { $0.inUse },
        "micDevices": ms.map { ["name": $0.name, "inUse": $0.inUse] },
        "micApps": micApps(),
        "vncPeers": vncPeers(),
        "screenRecording": attributions.contains { $0.hasPrefix("scr:") },
        "indicators": attributions,
        "indicatorShowing": indicatorWindows() > 0,
    ]
}

func line(_ s: [String: Any]) -> String {
    let cam = (s["camera"] as! Bool) ? "ON " : "off"
    let mic = (s["mic"] as! Bool) ? "ON " : "off"
    let apps = (s["micApps"] as! [String]).joined(separator: ", ")
    let vnc = (s["vncPeers"] as! [String]).joined(separator: ", ")
    let t = ISO8601DateFormatter().string(from: Date())
    let scr = (s["screenRecording"] as! Bool) ? "ON " : "off"
    let ind = (s["indicators"] as! [String]).joined(separator: ", ")
    return "\(t) camera=\(cam) mic=\(mic) screen=\(scr) dots=[\(ind)] micApps=[\(apps)] vnc=[\(vnc)]"
}

if CommandLine.arguments.contains("--watch") {
    setvbuf(stdout, nil, _IOLBF, 0)
    let watcher = AttributionWatcher()
    while true { print(line(snapshot(watcher.current))); sleep(1) }
} else {
    let data = try! JSONSerialization.data(withJSONObject: snapshot(lastAttributions()), options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
}
