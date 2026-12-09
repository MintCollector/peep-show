import CoreAudio
import Foundation
import PeepShowCore

/// Where sound goes right now: headphones (only the person hears it) or speakers.
public final class AudioRouteMonitor: @unchecked Sendable {
    private let onChange: @Sendable (AudioRoute) -> Void
    private let queue = DispatchQueue(label: "peepshow.route")
    private var watched: Set<AudioObjectID> = []
    private var current: AudioRoute = .unknown

    public init(onChange: @escaping @Sendable (AudioRoute) -> Void) {
        self.onChange = onChange
    }

    public var route: AudioRoute { queue.sync { current } }

    public func start() {
        queue.async { [self] in
            CA.listen(CA.system, kAudioHardwarePropertyDefaultOutputDevice, queue: queue) { [weak self] in self?.refresh() }
            refresh()
        }
    }

    private func refresh() {
        let device = CA.uint32(CA.system, kAudioHardwarePropertyDefaultOutputDevice) ?? 0
        if device != 0, watched.insert(device).inserted {
            CA.listen(device, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput, queue: queue) { [weak self] in
                self?.refresh()
            }
        }
        let route = Self.route(of: device)
        if route != current {
            current = route
            onChange(route)
        }
    }

    static func route(of device: AudioObjectID) -> AudioRoute {
        guard device != 0, let transport = CA.uint32(device, kAudioDevicePropertyTransportType) else { return .unknown }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB:
            return .headphones
        case kAudioDeviceTransportTypeBuiltIn:
            switch CA.uint32(device, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput) {
            case fourCC("hdpn"): return .headphones
            case fourCC("ispk"): return .speakers
            default: return .unknown
            }
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeAirPlay,
             kAudioDeviceTransportTypeThunderbolt:
            return .speakers
        default:
            return .unknown
        }
    }

    static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
