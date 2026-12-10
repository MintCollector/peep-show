import Foundation

public struct Decision: Equatable, Sendable {
    public let level: Level
    /// The live sensors that count (enabled, not ignored).
    public let reasons: [LiveSensor]
    public let privateWindows: [PrivateWindow]

    public init(level: Level, reasons: [LiveSensor], privateWindows: [PrivateWindow]) {
        self.level = level
        self.reasons = reasons
        self.privateWindows = privateWindows
    }

    public static let quiet = Decision(level: .none, reasons: [], privateWindows: [])
}

/// Decides how loud the warning is. Warns when a private window is open and any counting
/// sensor is live. A dismissed warning stays away until something new appears.
public struct WarningEngine {
    private var last: Decision = .quiet
    private var dismissedReasons: Set<LiveSensor>?
    private var dismissedWindows: Set<String> = []

    public init() {}

    public mutating func evaluate(_ s: Snapshot, settings: Settings, now: Date) -> Decision {
        let raw = Self.decide(s, settings: settings, now: now)
        last = raw
        guard raw.level != .none else {
            dismissedReasons = nil
            return raw
        }
        if let reasons = dismissedReasons {
            let nothingNew = Set(raw.reasons).isSubset(of: reasons) && Set(raw.privateWindows.map(\.identity)).isSubset(of: dismissedWindows)
            if nothingNew { return .quiet }
            dismissedReasons = nil
        }
        return raw
    }

    public mutating func dismiss() {
        dismissedReasons = Set(last.reasons)
        dismissedWindows = Set(last.privateWindows.map(\.identity))
    }

    static func decide(_ s: Snapshot, settings: Settings, now: Date) -> Decision {
        if let until = settings.pausedUntil, until > now { return .quiet }
        guard !s.privateWindows.isEmpty else { return .quiet }
        let reasons = s.live.filter { live in
            settings.enabled[live.sensor] ?? true && !(live.app.map(settings.ignoredApps.contains) ?? false)
        }
        let level = reasons.map { settings.levels[$0.sensor] ?? .full }.max() ?? .none
        return level == .none ? .quiet : Decision(level: level, reasons: reasons, privateWindows: s.privateWindows)
    }
}

/// Which private windows to close or quit for a warning: only the level's chosen action, only
/// windows not already acted on in the previous decision, and never for the test warning.
public enum PrivateWindowActions {
    public struct Plan: Equatable, Sendable {
        public let action: PrivateWindowAction
        public let windows: [PrivateWindow]
    }

    public static func plan(decision: Decision, previous: Decision, settings: Settings) -> Plan? {
        guard decision.level > .none else { return nil }
        let action = settings.style(for: decision.level).action
        guard action != .none else { return nil }
        let before = Set(previous.privateWindows.map(\.identity))
        let windows = decision.privateWindows.filter { $0.bundleID != "test" && !before.contains($0.identity) }
        return windows.isEmpty ? nil : Plan(action: action, windows: windows)
    }
}
