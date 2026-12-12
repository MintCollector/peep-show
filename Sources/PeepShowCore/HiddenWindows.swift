import Foundation

/// Which private windows Peep Show has hidden. One stops counting as open once it's really out of
/// view, and counts again as soon as someone brings it back.
public struct HiddenWindows: Sendable {
    /// How long a window may take to go: it may have to leave full screen first.
    public static let settle: TimeInterval = 4

    private struct Entry { var since: Date; var confirmed = false }
    private var entries: [String: Entry] = [:]

    public init() {}

    public mutating func hide(_ identity: String, now: Date) {
        entries[identity] = Entry(since: now)
    }

    public func isTracking(_ identity: String) -> Bool { entries[identity] != nil }

    public enum State: Equatable, Sendable {
        /// Not hidden by Peep Show, or not gone yet: it counts as open.
        case open
        case hidden
        /// It was hidden and has just been brought back: it counts as open again.
        case restored
    }

    /// Call on each scan with whether the window is out of view right now.
    public mutating func update(_ identity: String, away: Bool, now: Date) -> State {
        guard let entry = entries[identity] else { return .open }
        if away {
            entries[identity]?.confirmed = true
            return .hidden
        }
        if entry.confirmed {
            entries[identity] = nil
            return .restored
        }
        if now.timeIntervalSince(entry.since) > Self.settle { entries[identity] = nil }
        return .open
    }

    /// Forgets an app's windows that are gone.
    public mutating func keep(_ identities: Set<String>, bundleID: String) {
        entries = entries.filter { !$0.key.hasPrefix("\(bundleID)|") || identities.contains($0.key) }
    }

    public func hasAny(bundleID: String) -> Bool { entries.keys.contains { $0.hasPrefix("\(bundleID)|") } }
}
