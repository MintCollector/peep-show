import CoreMediaIO
import Foundation

/// Reports whether any camera is in use, event-driven. macOS doesn't say which app.
public final class CameraMonitor: @unchecked Sendable {
    private let onChange: @Sendable (Bool) -> Void
    private let queue = DispatchQueue(label: "peepshow.camera")
    private var watched: Set<CMIOObjectID> = []
    private var current: Bool?

    public init(onChange: @escaping @Sendable (Bool) -> Void) {
        self.onChange = onChange
    }

    public var isOn: Bool { queue.sync { current ?? false } }

    public func start() {
        queue.async { [self] in
            var a = Self.addr(kCMIOHardwarePropertyDevices)
            CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &a, queue) { [weak self] _, _ in
                self?.refresh()
            }
            refresh()
        }
    }

    private func refresh() {
        let devices = Self.devices()
        for d in devices where watched.insert(d).inserted {
            var a = Self.addr(kCMIODevicePropertyDeviceIsRunningSomewhere)
            CMIOObjectAddPropertyListenerBlock(d, &a, queue) { [weak self] _, _ in self?.refresh() }
        }
        let on = devices.contains { Self.isRunning($0) }
        if on != current {
            current = on
            onChange(on)
        }
    }

    static func addr(_ sel: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(sel),
                                  mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    static func devices() -> [CMIOObjectID] {
        var a = addr(kCMIOHardwarePropertyDevices)
        let sys = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(sys, &a, 0, nil, &size) == 0, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(sys, &a, 0, nil, size, &used, &ids) == 0 else { return [] }
        return ids
    }

    static func isRunning(_ id: CMIOObjectID) -> Bool {
        var a = addr(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var running: UInt32 = 0
        var used: UInt32 = 0
        return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &running) == 0 && running != 0
    }
}
