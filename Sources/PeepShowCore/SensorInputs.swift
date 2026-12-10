import Foundation

/// What the monitors last reported, merged into one `Snapshot`. The app and `peepshow-dump`
/// each keep one, so both see the same "what's live" rules.
public struct SensorInputs: Equatable, Sendable {
    /// When the camera came on; nil while it's off.
    public var cameraSince: Date?
    public var mic: [LiveSensor]
    public var screen: ScreenShareState
    public var vnc: Bool
    public var privateWindows: [PrivateWindow]

    public init(cameraSince: Date? = nil, mic: [LiveSensor] = [], screen: ScreenShareState = ScreenShareState(),
                vnc: Bool = false, privateWindows: [PrivateWindow] = []) {
        self.cameraSince = cameraSince
        self.mic = mic
        self.screen = screen
        self.vnc = vnc
        self.privateWindows = privateWindows
    }

    /// Camera from the hardware, named by the privacy dots when they say; screen from the dots;
    /// mic from CoreAudio, which names apps itself.
    public func snapshot(settings: Settings, now: Date) -> Snapshot {
        let dots = screen.attributions
        var live = CameraSensor.live(on: cameraSince != nil, since: cameraSince, attributions: dots,
                                     ignoredApps: settings.ignoredApps, now: now)
        live += mic
        live += dots.filter { $0.sensor == .screen }.map { LiveSensor(sensor: .screen, app: $0.app) }
        if vnc { live.append(LiveSensor(sensor: .vnc, app: nil)) }
        return Snapshot(live: live, privateWindows: privateWindows, shareFilter: screen.shareFilter,
                        shareAudio: screen.shareAudio, screenDetectionDegraded: screen.degraded)
    }

    /// The next moment the answer can change with no new input: a camera's wait for its app's
    /// name ends, or a pause ends. Nil when nothing is waiting.
    public func nextChange(settings: Settings, now: Date) -> Date? {
        let graceEnd = CameraSensor.graceEnd(since: cameraSince, attributions: screen.attributions,
                                             ignoredApps: settings.ignoredApps)
        return [graceEnd, settings.pauseEnd(now: now)].compactMap { $0 }.filter { $0 > now }.min()
    }
}
