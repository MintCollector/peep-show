import AppKit
import AudioToolbox
import CoreAudio
import PeepShowCore

/// Silences a browser whose private windows were just hidden, by the narrowest means that works:
/// its private tabs, else the whole browser, else the whole Mac. Never shows a permission prompt:
/// a call or a share may be live. `SoundSetup` asks ahead of time.
final class Silencer: @unchecked Sendable {
    private enum Means {
        case tabs, browser, mac
        /// Nothing is playing and the tabs couldn't be muted: watched in case something starts.
        case waiting
    }

    /// Everything below runs here, so a mute and its undo land in the order they were asked for.
    private let queue = DispatchQueue(label: "peepshow.sound", qos: .userInteractive)
    private var active: [String: (pid: pid_t, means: Means, windows: [CGWindowID])] = [:]
    private var browserMutes: [String: BrowserMute] = [:]
    private let mac = MacMute()

    /// `windows`: the browser's private windows.
    func silence(_ bundleID: String, pid: pid_t, windows: [CGWindowID]) {
        queue.async { [self] in
            active[bundleID] = (pid, active[bundleID]?.means ?? .waiting, windows)
            if AutomationPermission.status(bundleID) == .allowed, let dialect = Browsers.dialect(of: bundleID),
               AppleScript.run(BrowserSoundScript.script(for: bundleID, dialect), BrowserSoundScript.mute, windows) == .done {
                // A wider mute from before isn't needed any more.
                widen(bundleID, pid: pid, to: .tabs)
            } else {
                muteWidely(bundleID, pid: pid)
            }
        }
    }

    /// Covers sound that started since: a new audio process, a new output device. Cheap.
    func recheck() {
        queue.async { [self] in
            for (id, entry) in active where entry.means != .tabs { muteWidely(id, pid: entry.pid) }
        }
    }

    /// Gives the sound back.
    func release(_ bundleID: String) {
        queue.async { [self] in undo(bundleID) }
    }

    /// Gives all sound back and waits for it: for quitting.
    func releaseAll() {
        queue.sync { for id in Array(active.keys) { undo(id) } }
    }

    private func muteWidely(_ id: String, pid: pid_t) {
        let processes = AudioProcesses.of(app: pid)
        if AudioCapturePermission.status == .allowed, !processes.isEmpty {
            if browserMutes[id]?.processes == processes { return widen(id, pid: pid, to: .browser) }
            if let mute = BrowserMute(processes) {
                browserMutes[id] = mute
                return widen(id, pid: pid, to: .browser)
            }
        }
        // Never cut the person's call for a browser that isn't making a sound.
        guard active[id]?.means == .mac || AudioProcesses.arePlaying(processes) else {
            return widen(id, pid: pid, to: .waiting)
        }
        mac.mute()
        widen(id, pid: pid, to: .mac)
    }

    /// Records how the browser is silenced now and drops any other means.
    private func widen(_ id: String, pid: pid_t, to means: Means) {
        active[id] = (pid, means, active[id]?.windows ?? [])
        if means != .browser { browserMutes[id] = nil }
        if !active.values.contains(where: { $0.means == .mac }) { mac.restore() }
    }

    private func undo(_ id: String) {
        guard let entry = active.removeValue(forKey: id) else { return }
        if entry.means == .tabs, let dialect = Browsers.dialect(of: id) {
            _ = AppleScript.run(BrowserSoundScript.script(for: id, dialect), BrowserSoundScript.unmute, entry.windows)
        }
        browserMutes[id] = nil
        if !active.values.contains(where: { $0.means == .mac }) { mac.restore() }
    }
}

/// Keeps some processes' sound from the speakers for as long as it lives.
private final class BrowserMute {
    let processes: Set<AudioObjectID>
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var reader: AudioDeviceIOProcID?

    /// Nil when macOS refuses any step, so a wider mute is used instead.
    init?(_ processes: Set<AudioObjectID>) {
        self.processes = processes
        guard #available(macOS 14.2, *) else { return nil }
        let description = CATapDescription(stereoMixdownOfProcesses: Array(processes))
        description.name = "Peep Show mute"
        description.isPrivate = true
        description.muteBehavior = .muted
        // A tap alone silences nothing, whatever `.muted` promises: the sound plays on until
        // something reads the tap (heard with a microphone, macOS 27). So read it and drop it all.
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Peep Show mute",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr,
              AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&reader, device, nil, { _, _, _, _, _ in }) == noErr,
              AudioDeviceStart(device, reader) == noErr else { return nil }
    }

    deinit {
        if let reader {
            AudioDeviceStop(device, reader)
            AudioDeviceDestroyIOProcID(device, reader)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if #available(macOS 14.2, *), tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
    }
}

/// The CoreAudio process objects that play an app's sound. A browser plays from helper processes.
enum AudioProcesses {
    static func of(app pid: pid_t) -> Set<AudioObjectID> {
        Set(CA.ids(CA.system, kAudioHardwarePropertyProcessObjectList).filter {
            guard let p = CA.uint32($0, kAudioProcessPropertyPID).map({ pid_t(bitPattern: $0) }) else { return false }
            return p == pid || responsible(for: p) == pid
        })
    }

    static func arePlaying(_ processes: Set<AudioObjectID>) -> Bool {
        processes.contains { (CA.uint32($0, kAudioProcessPropertyIsRunningOutput) ?? 0) != 0 }
    }

    /// The app macOS holds responsible for a helper. No public call gives it, and the parent
    /// process doesn't either: Safari's helpers are started by launchd.
    private static let responsibleFor: (@convention(c) (pid_t) -> pid_t)? = {
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(f, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    private static func responsible(for pid: pid_t) -> pid_t? { responsibleFor?(pid) }
}

/// Mutes the Mac's output and puts it back. A device is muted at most once, so turning the sound
/// back on by hand sticks.
final class MacMute {
    private enum Undo { case unmute, volume(Float32), nothing }
    private var touched: [AudioObjectID: Undo] = [:]

    func mute() {
        let device = CA.uint32(CA.system, kAudioHardwarePropertyDefaultOutputDevice) ?? 0
        guard device != 0, touched[device] == nil else { return }
        let out = kAudioObjectPropertyScopeOutput
        if CA.isSettable(device, kAudioDevicePropertyMute, out) {
            if CA.uint32(device, kAudioDevicePropertyMute, out) == 1 { touched[device] = .nothing; return }
            if CA.set(device, kAudioDevicePropertyMute, out, UInt32(1)) { touched[device] = .unmute; return }
        }
        let volume = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        if let old = CA.float32(device, volume, out), CA.set(device, volume, out, Float32(0)) {
            touched[device] = .volume(old)
        }
    }

    func restore() {
        let out = kAudioObjectPropertyScopeOutput
        for (device, undo) in touched {
            switch undo {
            case .unmute: _ = CA.set(device, kAudioDevicePropertyMute, out, UInt32(0))
            case let .volume(old):
                let volume = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
                // Turned up by hand since: leave it.
                if CA.float32(device, volume, out) == 0 { _ = CA.set(device, volume, out, old) }
            case .nothing: break
            }
        }
        touched = [:]
    }
}

enum AppleScript {
    /// Runs a script with some JavaScript and window IDs as its arguments. Stopped after 4 s.
    static func run(_ script: String, _ javascript: String, _ windows: [CGWindowID] = []) -> BrowserSoundScript.Outcome {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script, javascript] + windows.map(String.init)
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return .failed }
        let stop = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: stop)
        defer { stop.cancel() }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? .init(output: String(decoding: data, as: UTF8.self)) : .failed
    }
}
