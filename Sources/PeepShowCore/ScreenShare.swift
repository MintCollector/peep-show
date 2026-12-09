import Foundation

/// What the privacy-dot and capture logs say right now.
public struct ScreenShareState: Equatable, Sendable {
    public var attributions: [Attribution]
    public var shareFilter: ShareFilter?
    public var shareAudio: Bool?
    public var degraded: Bool

    public init(attributions: [Attribution] = [], shareFilter: ShareFilter? = nil, shareAudio: Bool? = nil,
                degraded: Bool = false) {
        self.attributions = attributions
        self.shareFilter = shareFilter
        self.shareAudio = shareAudio
        self.degraded = degraded
    }
}

/// Folds log lines into `ScreenShareState`. replayd logs every capture (picker thumbnails,
/// screenshots, menu bar managers), so the shared display is the one captured as the share began;
/// a second display seen during the share means it can't be told, and the filter is dropped.
public struct ScreenShareReducer: Sendable {
    public private(set) var state = ScreenShareState()
    /// The last capture seen while no share was live: the share's own capture logs just before
    /// Control Center shows the dot.
    private var beforeShare: ShareFilter?
    private var ambiguous = false

    public init() {}

    private var sharing: Bool { state.attributions.contains { $0.sensor == .screen } }

    public mutating func attributions(_ a: [Attribution]) {
        let wasSharing = sharing
        state.attributions = a
        if !sharing {
            state.shareFilter = nil
            state.shareAudio = nil
            ambiguous = false
        } else if !wasSharing {
            state.shareFilter = beforeShare
            beforeShare = nil
        }
    }

    public mutating func filter(_ f: ShareFilter) {
        guard sharing else { beforeShare = f; return }
        guard !ambiguous else { return }
        if let current = state.shareFilter, current.displayID != f.displayID {
            state.shareFilter = nil
            ambiguous = true
        } else {
            state.shareFilter = f
        }
    }

    public mutating func audio(_ on: Bool) { state.shareAudio = on }

    /// History read at launch or after the stream restarts. Only fills what live lines haven't.
    public mutating func seed(attributions a: [Attribution], filter: ShareFilter?, audio: Bool?) {
        state.attributions = a
        guard sharing else {
            state.shareFilter = nil
            state.shareAudio = nil
            return
        }
        if !ambiguous { state.shareFilter = state.shareFilter ?? filter }
        state.shareAudio = state.shareAudio ?? audio
    }
}

/// How far back to read the privacy-dot history at launch. Lines from before this boot, or before
/// Control Center last started, describe dots that are gone.
public enum SeedWindow {
    public static func start(boot: Date, controlCenterLaunch: Date?, now: Date) -> Date {
        max(boot, controlCenterLaunch ?? boot, now.addingTimeInterval(-86_400))
    }
}

/// Wait before restarting a `log stream` that died: doubles while it keeps dying at once, up to a
/// minute, and starts over once a run lasted a while.
public struct RestartBackoff: Sendable {
    private var delay: TimeInterval = 0

    public init() {}

    public mutating func next(ranFor: TimeInterval) -> TimeInterval {
        delay = ranFor >= 10 || delay == 0 ? 2 : min(delay * 2, 60)
        return delay
    }
}

/// `log stream` processes Peep Show started before it crashed or was killed: same predicate,
/// adopted by launchd (parent pid 1).
public enum OrphanStreams {
    public static func pids(psOutput: String, predicates: [String]) -> [Int32] {
        psOutput.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, parts[1] == "1", let pid = Int32(parts[0]),
                  parts[2].hasPrefix("/usr/bin/log stream"),
                  predicates.contains(where: { parts[2].hasSuffix($0) }) else { return nil }
            return pid
        }
    }
}
