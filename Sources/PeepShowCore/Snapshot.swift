import Foundation

/// A sensor that is on right now, and the app using it when macOS says which.
public struct LiveSensor: Equatable, Hashable, Sendable {
    public let sensor: Sensor
    public let app: String?

    public init(sensor: Sensor, app: String?) {
        self.sensor = sensor
        self.app = app
    }
}

/// Everything Peep Show knows about the Mac at one moment.
public struct Snapshot: Equatable, Sendable {
    public var live: [LiveSensor]
    public var privateWindows: [PrivateWindow]
    public var shareFilter: ShareFilter?
    /// Whether the screen capture includes the computer's sound; nil when unknown.
    public var shareAudio: Bool?
    public var screenDetectionDegraded: Bool

    public init(live: [LiveSensor], privateWindows: [PrivateWindow], shareFilter: ShareFilter?,
                shareAudio: Bool?, screenDetectionDegraded: Bool) {
        self.live = live
        self.privateWindows = privateWindows
        self.shareFilter = shareFilter
        self.shareAudio = shareAudio
        self.screenDetectionDegraded = screenDetectionDegraded
    }

    public static let empty = Snapshot(live: [], privateWindows: [], shareFilter: nil, shareAudio: nil,
                                       screenDetectionDegraded: false)

    /// A screen capture or Apple Screen Sharing is live: anything on screen may be seen.
    public var isSharingScreen: Bool { live.contains { $0.sensor == .screen || $0.sensor == .vnc } }

    /// The screen may be seen by others: a share is live, or detection is degraded so one might be.
    /// The menu bar then looks idle and never says "private".
    public var mayBeSeen: Bool { isSharingScreen || screenDetectionDegraded }
}
