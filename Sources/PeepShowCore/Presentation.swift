import Foundation

/// The menu bar icon. While a screen is shared the menu bar may be seen, so it looks idle.
public enum MenuIconState: Equatable, Sendable {
    case idle, live, warning

    public static func from(_ d: Decision, _ s: Snapshot) -> MenuIconState {
        if s.isSharingScreen { return .idle }
        if d.level > .none { return .warning }
        return s.live.isEmpty ? .idle : .live
    }
}

public enum AudioRoute: Sendable { case headphones, speakers, unknown }

public enum AlertOutput: Equatable, Sendable { case sound, haptic, none }

public enum AlertOutputChooser {
    /// No app can keep its sound out of a call: sound only goes to headphones, and never while a
    /// screen share might be carrying the computer's sound.
    public static func choose(level: Level, settings: Settings, route: AudioRoute, snapshot: Snapshot) -> AlertOutput {
        guard level == .full else { return .none }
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
