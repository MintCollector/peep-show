import Foundation

public enum Level: Int, Codable, Comparable, Sendable {
    case none, gentle, full
    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

public enum BannerSize: String, Codable, CaseIterable, Sendable { case medium, large, fullWidth }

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
    public var flash: Bool
    public var bannerSize: BannerSize
    public var startAtLogin: Bool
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
        flash: false,
        bannerSize: .large,
        startAtLogin: true,
        pausedUntil: nil)

    public init(enabled: [Sensor: Bool], levels: [Sensor: Level], watchedApps: [String], scanAllApps: Bool,
                markers: [WindowMarker], ignoredApps: [String], leakyApps: [String], soundEnabled: Bool,
                soundName: String, hapticEnabled: Bool, flash: Bool, bannerSize: BannerSize,
                startAtLogin: Bool, pausedUntil: Date?) {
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
        self.flash = flash
        self.bannerSize = bannerSize
        self.startAtLogin = startAtLogin
        self.pausedUntil = pausedUntil
    }

    enum CodingKeys: String, CodingKey {
        case enabled, levels, watchedApps, scanAllApps, markers, ignoredApps, leakyApps, soundEnabled,
             soundName, hapticEnabled, flash, bannerSize, startAtLogin, pausedUntil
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
        flash = get(.flash, d.flash)
        bannerSize = get(.bannerSize, d.bannerSize)
        startAtLogin = get(.startAtLogin, d.startAtLogin)
        pausedUntil = try? c.decodeIfPresent(Date.self, forKey: .pausedUntil)
    }
}

extension Settings {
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
