import CoreAudio
import Foundation
import PeepShowCore

/// Reports which apps are recording from any input device, event-driven.
public final class MicMonitor: @unchecked Sendable {
    private var changes: Changes<[LiveSensor]>
    private let queue = DispatchQueue(label: "peepshow.mic")
    private var watched: Set<AudioObjectID> = []

    public init(onChange: @escaping @Sendable ([LiveSensor]) -> Void) {
        changes = Changes(onChange)
    }

    public func start() {
        queue.async { [self] in
            CA.listen(CA.system, kAudioHardwarePropertyDevices, queue: queue) { [weak self] in self?.refresh() }
            CA.listen(CA.system, kAudioHardwarePropertyProcessObjectList, queue: queue) { [weak self] in self?.refresh() }
            refresh()
        }
    }

    /// Runs on `queue`. Re-reads everything and listens to any new device or process.
    private func refresh() {
        let inputs = CA.ids(CA.system, kAudioHardwarePropertyDevices)
            .filter { !CA.ids($0, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty }
        let processes = CA.ids(CA.system, kAudioHardwarePropertyProcessObjectList)
        // Only a trigger, never the answer: a recording starting reliably fires this, while the
        // per-process listener below may not (tested: without it, ffmpeg recording went unseen).
        for d in inputs where watched.insert(d).inserted {
            CA.listen(d, kAudioDevicePropertyDeviceIsRunningSomewhere, queue: queue) { [weak self] in self?.refresh() }
        }
        for p in processes where watched.insert(p).inserted {
            CA.listen(p, kAudioProcessPropertyIsRunningInput, queue: queue) { [weak self] in self?.refresh() }
        }

        // Per-process input only: a device "running somewhere" also counts playback on a headset.
        let live: [LiveSensor] = processes.compactMap { p in
            let pid = CA.uint32(p, kAudioProcessPropertyPID).map { pid_t(bitPattern: $0) }
            // Muting a browser reads its sound, which can count as input. Peep Show never uses the mic.
            guard (CA.uint32(p, kAudioProcessPropertyIsRunningInput) ?? 0) != 0, pid != getpid() else { return nil }
            if let bundle = CA.string(p, kAudioProcessPropertyBundleID), !bundle.isEmpty {
                return LiveSensor(sensor: .mic, app: bundle)
            }
            return LiveSensor(sensor: .mic, app: pid.flatMap(processName))
        }

        changes.send(live)
    }
}
