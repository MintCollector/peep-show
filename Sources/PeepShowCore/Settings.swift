import Foundation

public enum Level: Int, Codable, Comparable, Sendable {
    case none, gentle, full
    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

public enum BannerSize: String, Codable, CaseIterable, Sendable { case medium, large, fullWidth }
public enum BannerPosition: String, Codable, CaseIterable, Sendable { case top, topRight, center }
public enum BannerColor: String, Codable, CaseIterable, Sendable { case red, orange, yellow, blue, purple }

/// What to do to a private window when a warning level appears.
public enum PrivateWindowAction: String, Codable, CaseIterable, Sendable {
    case none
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

    enum CodingKeys: String, CodingKey { case color, size, position, flash, alert, text, action, escalation, escalateAfter }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.decode(BannerColor.self, forKey: .color)
        size = try c.decode(BannerSize.self, forKey: .size)
        position = try c.decode(BannerPosition.self, forKey: .position)
        flash = try c.decode(Bool.self, forKey: .flash)
        alert = try c.decode(Bool.self, forKey: .alert)
        let saved = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? Self.defaultText
        text = saved == Self.oldDefaultText ? Self.defaultText : saved
        action = (try? c.decodeIfPresent(PrivateWindowAction.self, forKey: .action)) ?? .none
        escalation = (try? c.decodeIfPresent(PrivateWindowAction.self, forKey: .escalation)) ?? .none
        escalateAfter = (try? c.decodeIfPresent(Int.self, forKey: .escalateAfter)) ?? 15
    }

    public static let gentle = WarningStyle(color: .orange, size: .large, position: .top, flash: false, alert: false)
    public static let full = WarningStyle(color: .red, size: .large, position: .top, flash: false, alert: true)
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
    /// Apps whose screen capture can see Peep Show's hidden banner ("vnc" for Apple Screen Sharing).
    public var leakyApps: [String]
    public var soundEnabled: Bool
    public var soundName: String
    public var hapticEnabled: Bool
    /// The look of each warning level.
    public var styles: [Level: WarningStyle]
    public var startAtLogin: Bool
    /// ⌃⌥⌘P closes every private window.
    public var panicHotkey: Bool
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
        pausedUntil: nil)

    public init(enabled: [Sensor: Bool], levels: [Sensor: Level], watchedApps: [String], scanAllApps: Bool,
                markers: [WindowMarker], ignoredApps: [String], leakyApps: [String], soundEnabled: Bool,
                soundName: String, hapticEnabled: Bool, styles: [Level: WarningStyle],
                startAtLogin: Bool, panicHotkey: Bool, pausedUntil: Date?) {
        self.enabled = enabled
        self.levels = levels
        self.watchedApps = watchedApps
        self.scanAllApps = scanAllApps
        self.markers = markers
        self.ignoredApps = ignoredApps
        self.leakyApps = leakyApps
        self.soundEnabled = soundEnabled
        self.soundName = soundName
        self.hapticEnabled = hapticEnabled
        self.styles = styles
        self.startAtLogin = startAtLogin
        self.panicHotkey = panicHotkey
        self.pausedUntil = pausedUntil
    }

    enum CodingKeys: String, CodingKey {
        case enabled, levels, watchedApps, scanAllApps, markers, ignoredApps, leakyApps, soundEnabled,
             soundName, hapticEnabled, styles, startAtLogin, panicHotkey, pausedUntil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings.defaults
        func get<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: k)) ?? fallback
        }
        enabled = get(.enabled, d.enabled)
        levels = get(.levels, d.levels)
        watchedApps = get(.watchedApps, d.watchedApps)
        scanAllApps = get(.scanAllApps, d.scanAllApps)
        markers = get(.markers, d.markers)
        ignoredApps = get(.ignoredApps, d.ignoredApps)
        leakyApps = get(.leakyApps, d.leakyApps)
        soundEnabled = get(.soundEnabled, d.soundEnabled)
        soundName = get(.soundName, d.soundName)
        hapticEnabled = get(.hapticEnabled, d.hapticEnabled)
        styles = get(.styles, d.styles)
        startAtLogin = get(.startAtLogin, d.startAtLogin)
        panicHotkey = get(.panicHotkey, d.panicHotkey)
        pausedUntil = try? c.decodeIfPresent(Date.self, forKey: .pausedUntil)
    }
}

extension Settings {
    public func style(for level: Level) -> WarningStyle {
        styles[level] ?? (level == .gentle ? .gentle : .full)
    }

    /// When the current pause ends, or nil when not paused.
    public func pauseEnd(now: Date) -> Date? {
        guard let until = pausedUntil, until > now else { return nil }
        return until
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
