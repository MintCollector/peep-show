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
        guard device != 0, let t = CA.uint32(device, kAudioDevicePropertyTransportType) else { return .unknown }
        let transport: AudioTransport = switch t {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeUSB: .usb
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeAirPlay,
             kAudioDeviceTransportTypeThunderbolt: .display
        default: .other
        }
        let source = CA.uint32(device, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput).map(fourCCString)
        let hasMic = !CA.ids(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty
        return AudioRouteRules.route(transport: transport, builtInSource: source, hasMic: hasMic)
    }

    static func fourCCString(_ v: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8((v >> $0) & 0xFF) }, encoding: .ascii) ?? ""
    }

    static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
