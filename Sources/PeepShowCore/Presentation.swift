import Foundation

/// The menu bar icon. While a screen is shared the menu bar may be seen, so it looks idle.
public enum MenuIconState: Equatable, Sendable {
    /// `blind`: Accessibility is off, so private windows can't be seen.
    case idle, live, warning, blind

    public static func from(_ d: Decision, _ s: Snapshot, canSee: Bool = true) -> MenuIconState {
        // Degraded detection means a share may be live without our knowing.
        if s.isSharingScreen || s.screenDetectionDegraded { return .idle }
        if !canSee { return .blind }
        if d.level > .none { return .warning }
        return s.live.isEmpty ? .idle : .live
    }
}

public enum AudioRoute: Sendable { case headphones, speakers, unknown }

public enum AlertOutput: Equatable, Sendable { case sound, haptic, none }

public enum AlertOutputChooser {
    /// Only levels whose style asks for an alert. No app can keep its sound out of a call: sound only goes to headphones, and never while a
    /// screen share might be carrying the computer's sound.
    public static func choose(level: Level, settings: Settings, route: AudioRoute, snapshot: Snapshot) -> AlertOutput {
        guard level > .none, settings.style(for: level).alert else { return .none }
        let shareMayCarrySound = snapshot.isSharingScreen && snapshot.shareAudio != false
        if settings.soundEnabled, route == .headphones, !shareMayCarrySound { return .sound }
        return settings.hapticEnabled ? .haptic : .none
    }
}

public enum BannerPlacement: Equatable, Sendable {
    case display(UInt32), menuOnly

    public static func place(decision: Decision, snapshot: Snapshot, settings: Settings,
                             activeDisplays: [UInt32], mainDisplay: UInt32) -> BannerPlacement {
        let leaky = snapshot.live.contains { live in
            switch live.sensor {
            case .screen: live.app.map(settings.leakyApps.contains) ?? false
            case .vnc: settings.leakyApps.contains("vnc")
            default: false
            }
        }
        if leaky {
            guard let shared = snapshot.shareFilter?.displayID,
                  let other = activeDisplays.first(where: { $0 != shared }) else { return .menuOnly }
            return .display(other)
        }
        if let d = decision.privateWindows.first?.displayID, activeDisplays.contains(d) { return .display(d) }
        return .display(mainDisplay)
    }
}

public enum AudioTransport: Sendable { case builtIn, bluetooth, usb, display, other }

public enum AudioRouteRules {
    /// Bluetooth and USB outputs count as headphones only when they also have a mic (a headset);
    /// without one they may be speakers, which a call's mic would pick up.
    public static func route(transport: AudioTransport, builtInSource: String?, hasMic: Bool) -> AudioRoute {
        switch transport {
        case .bluetooth, .usb: hasMic ? .headphones : .unknown
        case .builtIn:
            switch builtInSource {
            case "hdpn": .headphones
            case "ispk": .speakers
            default: .unknown
            }
        case .display: .speakers
        case .other: .unknown
        }
    }
}
