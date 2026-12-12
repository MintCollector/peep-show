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

    /// Louder than `previous`, or a sensor or window it didn't have. A window that only moved to
    /// another display is the same window.
    public func isNew(since previous: Decision) -> Bool {
        previous.level < level || !Set(reasons).isSubset(of: Set(previous.reasons))
            || !Set(privateWindows.map(\.identity)).isSubset(of: Set(previous.privateWindows.map(\.identity)))
    }
}

/// How long a dismissed warning stays away. Either way, something new still warns.
public enum DismissChoice: CaseIterable, Sendable {
    /// Back after five minutes if the same thing is still going on.
    case fiveMinutes
    /// Away until something new appears, or this ends and happens again.
    case untilNextTime

    public func until(from now: Date) -> Date? { self == .fiveMinutes ? now.addingTimeInterval(5 * 60) : nil }
}

/// Decides how loud the warning is. Warns when a private window is open and any counting
/// sensor is live. A dismissed warning stays away until something new appears.
public struct WarningEngine {
    private var last: Decision = .quiet
    private var dismissedReasons: Set<LiveSensor>?
    private var dismissedWindows: Set<String> = []
    /// When a timed dismissal runs out; nil when none is running.
    public private(set) var dismissedUntil: Date?

    public init() {}

    public mutating func evaluate(_ s: Snapshot, settings: Settings, now: Date) -> Decision {
        let raw = Self.decide(s, settings: settings, now: now)
        last = raw
        if let until = dismissedUntil, now >= until { clearDismissal() }
        guard raw.level != .none else {
            // A timed one keeps its word even if the mic drops out for a moment.
            if dismissedUntil == nil { dismissedReasons = nil }
            return raw
        }
        if let reasons = dismissedReasons {
            let nothingNew = Set(raw.reasons).isSubset(of: reasons) && Set(raw.privateWindows.map(\.identity)).isSubset(of: dismissedWindows)
            if nothingNew { return .quiet }
            clearDismissal()
        }
        return raw
    }

    private mutating func clearDismissal() {
        dismissedReasons = nil
        dismissedUntil = nil
    }

    /// Dismisses what's showing, until `until` or, when nil, until next time.
    public mutating func dismiss(until: Date? = nil) {
        dismissedUntil = until
        dismissedReasons = Set(last.reasons)
        dismissedWindows = Set(last.privateWindows.map(\.identity))
    }

    static func decide(_ s: Snapshot, settings: Settings, now: Date) -> Decision {
        guard settings.pauseEnd(now: now) == nil, !s.privateWindows.isEmpty else { return .quiet }
        let reasons = s.live.filter { live in
            settings.isEnabled(live.sensor) && !(live.app.map(settings.ignoredApps.contains) ?? false)
        }
        let level = reasons.map { settings.level(for: $0.sensor) }.max() ?? .none
        return level == .none ? .quiet : Decision(level: level, reasons: reasons, privateWindows: s.privateWindows)
    }
}

/// Which private windows to close or quit for a warning: only the level's chosen action, and only
/// windows not already acted on in the previous decision.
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
        let windows = decision.privateWindows.filter { !before.contains($0.identity) }
        return windows.isEmpty ? nil : Plan(action: action, windows: windows)
    }
}

/// A warning left showing too long gets its level's escalation action.
public enum Escalation {
    public static func due(shownSince: Date?, now: Date, style: WarningStyle) -> PrivateWindowAction? {
        guard let at = dueAt(shownSince: shownSince, style: style), now >= at else { return nil }
        return style.escalation
    }

    /// When the escalation falls due, or nil when the style has none or nothing is showing.
    public static func dueAt(shownSince: Date?, style: WarningStyle) -> Date? {
        guard style.escalation != .none, let since = shownSince else { return nil }
        return since.addingTimeInterval(TimeInterval(style.escalateAfter))
    }
}

/// The camera as a live sensor. The camera hardware reports "on" a moment before Control Center
/// names the app; when some apps are ignored, wait up to 1.5 s for the name so an ignored app
/// doesn't flash a banner.
public enum CameraSensor {
    public static let grace: TimeInterval = 1.5

    public static func live(on: Bool, since: Date?, attributions: [Attribution], ignoredApps: [String],
                            now: Date) -> [LiveSensor] {
        guard on else { return [] }
        let apps = attributions.filter { $0.sensor == .camera }.map(\.app)
        if !apps.isEmpty { return apps.map { LiveSensor(sensor: .camera, app: $0) } }
        if let end = graceEnd(since: since, attributions: attributions, ignoredApps: ignoredApps), now < end { return [] }
        return [LiveSensor(sensor: .camera, app: nil)]
    }

    /// When an unnamed camera stops waiting for its app's name; nil when it isn't waiting.
    public static func graceEnd(since: Date?, attributions: [Attribution], ignoredApps: [String]) -> Date? {
        guard let since, !ignoredApps.isEmpty, !attributions.contains(where: { $0.sensor == .camera }) else { return nil }
        return since.addingTimeInterval(grace)
    }
}
