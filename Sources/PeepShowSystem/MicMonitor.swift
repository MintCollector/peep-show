import CoreAudio
import Foundation
import PeepShowCore

/// Reports which apps are recording from any input device, event-driven.
public final class MicMonitor: @unchecked Sendable {
    private let onChange: @Sendable ([LiveSensor]) -> Void
    private let queue = DispatchQueue(label: "peepshow.mic")
    private var watched: Set<AudioObjectID> = []
    private var current: [LiveSensor]?

    public init(onChange: @escaping @Sendable ([LiveSensor]) -> Void) {
        self.onChange = onChange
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
        for d in inputs where watched.insert(d).inserted {
            CA.listen(d, kAudioDevicePropertyDeviceIsRunningSomewhere, queue: queue) { [weak self] in self?.refresh() }
        }
        for p in processes where watched.insert(p).inserted {
            CA.listen(p, kAudioProcessPropertyIsRunningInput, queue: queue) { [weak self] in self?.refresh() }
        }

        var live: [LiveSensor] = processes.compactMap { p in
            guard (CA.uint32(p, kAudioProcessPropertyIsRunningInput) ?? 0) != 0 else { return nil }
            if let bundle = CA.string(p, kAudioProcessPropertyBundleID), !bundle.isEmpty {
                return LiveSensor(sensor: .mic, app: bundle)
            }
            let pid = CA.uint32(p, kAudioProcessPropertyPID).map { pid_t(bitPattern: $0) }
            return LiveSensor(sensor: .mic, app: pid.flatMap(processName))
        }
        let deviceRunning = inputs.contains { (CA.uint32($0, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0) != 0 }
        if live.isEmpty && deviceRunning { live = [LiveSensor(sensor: .mic, app: nil)] }

        if live != current {
            current = live
            onChange(live)
        }
    }
}
