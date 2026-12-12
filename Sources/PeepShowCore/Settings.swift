import Foundation

public enum Level: Int, Codable, Comparable, Sendable {
    case none, gentle, full
    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

public enum BannerSize: String, Codable, CaseIterable, Sendable { case medium, large, fullWidth }
public enum BannerPosition: String, Codable, CaseIterable, Sendable { case top, topRight, center }
public enum BannerColor: String, Codable, CaseIterable, Sendable { case red, orange, yellow, blue, purple }

/// How the banner looks. Each look sets its own size and place, except Bold.
public enum BannerLook: String, Codable, CaseIterable, Sendable {
    /// Notification card, top right. Capsule: a dark bar, top centre. Alert: a card in the centre.
    /// Bold: a solid slab of colour, sized and placed by the Size and Position settings.
    case card, capsule, alert, bold

    public var usesSizeAndPosition: Bool { self == .bold }
}

/// What to do to a private window when a warning level appears.
public enum PrivateWindowAction: String, Codable, CaseIterable, Sendable {
    case none
    /// Move the private windows out of view at once and silence them, where the browser allows it.
    /// Nothing closes.
    case hideWindows
    /// Close just the private windows; the app and its other windows stay.
    case closeWindows
    /// Kill the app that owns the private window at once (SIGKILL). Raw value kept from when it
    /// asked the app to quit, so saved settings still load.
    case quitApp
}

/// How one warning level looks and whether it makes a sound or buzz.
public struct WarningStyle: Codable, Equatable, Sendable {
    public var color: BannerColor
    public var size: BannerSize
    public var position: BannerPosition
    public var flash: Bool
    /// Sound (headphones only) or trackpad buzz when this level appears.
    public var alert: Bool
    /// The banner's headline.
    public var text: String
    public var action: PrivateWindowAction = .none
    /// What to do if this warning is still showing (not dismissed) after `escalateAfter` seconds.
    public var escalation: PrivateWindowAction = .none
    public var escalateAfter: Int = 15
    /// Nil in settings saved before looks existed: `Settings.look(for:)` gives the level's default.
    public var look: BannerLook?

    /// Safe if a share ever shows it: says nothing about private windows.
    public static let defaultText = "Heads up: you’re live"
    /// The old default, replaced on load.
    static let oldDefaultText = "Private window open"

    public init(color: BannerColor, size: BannerSize, position: BannerPosition, flash: Bool, alert: Bool,
                text: String = WarningStyle.defaultText) {
        self.color = color
        self.size = size
        self.position = position
        self.flash = flash
        self.alert = alert
        self.text = text
    }

    /// The text to show: the default when left blank.
    public var displayText: String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? Self.defaultText : t
    }

    public static let gentle: WarningStyle = {
        var s = WarningStyle(color: .orange, size: .large, position: .top, flash: false, alert: false)
        s.look = .card
        return s
    }()
    public static let full: WarningStyle = {
        var s = WarningStyle(color: .red, size: .large, position: .top, flash: false, alert: true)
        s.look = .alert
        return s
    }()
}

extension WarningStyle {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WarningStyle.full
        self.init(color: try c.decode(BannerColor.self, forKey: .color),
                  size: try c.decode(BannerSize.self, forKey: .size),
                  position: try c.decode(BannerPosition.self, forKey: .position),
                  flash: try c.decode(Bool.self, forKey: .flash),
                  alert: try c.decode(Bool.self, forKey: .alert))
        let saved = c.decode(.text, or: Self.defaultText)
        text = saved == Self.oldDefaultText ? Self.defaultText : saved
        action = c.decode(.action, or: d.action)
        escalation = c.decode(.escalation, or: d.escalation)
        escalateAfter = c.decode(.escalateAfter, or: d.escalateAfter)
        look = try? c.decodeIfPresent(BannerLook.self, forKey: .look)
    }
}

/// Everything the person can change. Stored as JSON; keys missing from a stored blob
/// fall back to the defaults one by one, so new settings never wipe old ones.
public struct Settings: Codable, Equatable, Sendable {
    public var enabled: [Sensor: Bool]
    public var levels: [Sensor: Level]
    public var watchedApps: [String]
    public var scanAllApps: Bool
    public var markers: [WindowMarker]
    public var ignoredApps: [String]
    /// Apps whose screen capture can see Peep Show's hidden banner (`vncLeakyID` for Apple Screen
    /// Sharing): use `leakyAppIDs` and `vncLeaky`.
    public var leakyApps: [String]
    public var soundEnabled: Bool
    public var soundName: String
    public var hapticEnabled: Bool
    /// The look of each warning level.
    public var styles: [Level: WarningStyle]
    public var startAtLogin: Bool
    /// `panicShortcut` closes every private window.
    public var panicHotkey: Bool
    public var panicShortcut: Shortcut
    public var pausedUntil: Date?

    public static let defaults = Settings(
        enabled: Dictionary(uniqueKeysWithValues: Sensor.allCases.map { ($0, true) }),
        levels: [.screen: .full, .vnc: .full, .camera: .full, .mic: .gentle],
        watchedApps: BrowserList.defaultBundleIDs,
        scanAllApps: true,
        markers: PrivateWindowMatcher.defaultMarkers,
        ignoredApps: [],
        leakyApps: [],
        soundEnabled: true,
        soundName: "Sosumi",
        hapticEnabled: true,
        styles: [.gentle: .gentle, .full: .full],
        startAtLogin: true,
        panicHotkey: true,
        panicShortcut: .panicDefault,
        pausedUntil: nil)
}

extension Settings {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings.defaults
        self.init(enabled: c.decode(.enabled, or: d.enabled),
                  levels: c.decode(.levels, or: d.levels),
                  watchedApps: c.decode(.watchedApps, or: d.watchedApps),
                  scanAllApps: c.decode(.scanAllApps, or: d.scanAllApps),
                  markers: c.decode(.markers, or: d.markers),
                  ignoredApps: c.decode(.ignoredApps, or: d.ignoredApps),
                  leakyApps: c.decode(.leakyApps, or: d.leakyApps),
                  soundEnabled: c.decode(.soundEnabled, or: d.soundEnabled),
                  soundName: c.decode(.soundName, or: d.soundName),
                  hapticEnabled: c.decode(.hapticEnabled, or: d.hapticEnabled),
                  styles: c.decode(.styles, or: d.styles),
                  startAtLogin: c.decode(.startAtLogin, or: d.startAtLogin),
                  panicHotkey: c.decode(.panicHotkey, or: d.panicHotkey),
                  panicShortcut: c.decode(.panicShortcut, or: d.panicShortcut),
                  pausedUntil: c.decode(.pausedUntil, or: nil))
    }

    public func style(for level: Level) -> WarningStyle {
        styles[level] ?? (level == .gentle ? .gentle : .full)
    }

    /// The level's look: its own, or the level's default when none was saved.
    public func look(for level: Level) -> BannerLook {
        style(for: level).look ?? (level == .gentle ? WarningStyle.gentle : .full).look ?? .bold
    }

    /// Whether this sensor counts. Sensors missing from a stored blob count.
    public func isEnabled(_ sensor: Sensor) -> Bool { enabled[sensor, default: true] }

    public func level(for sensor: Sensor) -> Level { levels[sensor, default: .full] }

    /// Stands for Apple Screen Sharing in `leakyApps`.
    static let vncLeakyID = "vnc"

    /// Apple Screen Sharing can see the hidden banner.
    public var vncLeaky: Bool {
        get { leakyApps.contains(Self.vncLeakyID) }
        set {
            leakyApps.removeAll { $0 == Self.vncLeakyID }
            if newValue { leakyApps.append(Self.vncLeakyID) }
        }
    }

    /// The real apps in `leakyApps`, without the Apple Screen Sharing entry.
    public var leakyAppIDs: [String] {
        get { leakyApps.filter { $0 != Self.vncLeakyID } }
        set { leakyApps = newValue + (vncLeaky ? [Self.vncLeakyID] : []) }
    }

    /// When the current pause ends, or nil when not paused.
    public func pauseEnd(now: Date) -> Date? {
        guard let until = pausedUntil, until > now else { return nil }
        return until
    }
}

/// Quick pauses offered in the menu and in Settings.
public enum PausePreset: CaseIterable, Sendable {
    case fifteenMinutes, oneHour, untilTomorrow

    public func until(from now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .fifteenMinutes: now.addingTimeInterval(15 * 60)
        case .oneHour: now.addingTimeInterval(3600)
        case .untilTomorrow: calendar.startOfDay(for: now.addingTimeInterval(86_400))
        }
    }
}

extension KeyedDecodingContainer {
    /// The value at `key`, or `fallback` when it's missing or unreadable, so new or broken keys
    /// never wipe the rest.
    func decode<T: Decodable>(_ key: Key, or fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

/// Keeps `Settings` as JSON in one UserDefaults key.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "settings") {
        self.defaults = defaults
        self.key = key
    }

    public var settings: Settings {
        get {
            guard let data = defaults.data(forKey: key),
                  let s = try? JSONDecoder().decode(Settings.self, from: data) else { return .defaults }
            return s
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: key) }
        }
    }
}
