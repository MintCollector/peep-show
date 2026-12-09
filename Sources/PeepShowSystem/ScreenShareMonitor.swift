import CoreGraphics
import Foundation
import PeepShowCore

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

/// Watches Control Center's privacy-dot log (which sensor, which app) and replayd's capture log
/// (which display, whole screen or windows, with or without sound). Both are undocumented.
public final class ScreenShareMonitor: @unchecked Sendable {
    public static let controlCenterPredicate = "process == \"ControlCenter\" AND category == \"sensor-indicators\" " +
        "AND eventMessage BEGINSWITH \"Active activity attributions changed\""
    public static let replaydPredicate = "process == \"replayd\" AND (eventMessage CONTAINS \"SLContentFilter initWithDisplay\" " +
        "OR eventMessage CONTAINS \"audioEnabled=\")"

    private let onChange: @Sendable (ScreenShareState) -> Void
    private let queue = DispatchQueue(label: "peepshow.screen")
    private var state = ScreenShareState()
    private var liveLines = 0
    private var restarting = false
    private var mismatchSince: Date?
    private var streams: [LogStream] = []
    private var timer: DispatchSourceTimer?

    public init(onChange: @escaping @Sendable (ScreenShareState) -> Void) {
        self.onChange = onChange
    }

    public var controlCenterStream: LogStream? { streams.first }

    public func start() {
        let cc = LogStream(predicate: Self.controlCenterPredicate,
                           onLine: { [weak self] line in self?.queue.async { self?.controlCenter(line) } },
                           onRunningChange: { [weak self] running in self?.queue.async { self?.streamRunning(running) } })
        let rp = LogStream(predicate: Self.replaydPredicate,
                           onLine: { [weak self] line in self?.queue.async { self?.replayd(line) } },
                           onRunningChange: { _ in })
        streams = [cc, rp]
        cc.start()
        rp.start()
        seed(last: "1d")
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 3, repeating: 3)
        t.setEventHandler { [weak self] in self?.checkIndicators() }
        t.resume()
        timer = t
    }

    private func controlCenter(_ line: String) {
        guard let a = AttributionParser.parse(line) else { return }
        liveLines += 1
        state.attributions = a
        if !a.contains(where: { $0.sensor == .screen }) {
            state.shareFilter = nil
            state.shareAudio = nil
        }
        publish()
    }

    private func replayd(_ line: String) {
        if let f = ShareFilterParser.parse(line) {
            state.shareFilter = f
            publish()
        } else if let audio = ShareAudioParser.parse(line) {
            state.shareAudio = audio
            publish()
        }
    }

    /// Reads recent history, so a share that was already running (at launch, or while the stream
    /// was down) is seen. Live lines that arrived meanwhile win.
    private func seed(last: String) {
        let generation = liveLines
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let cc = runCommand("/usr/bin/log", ["show", "--style", "compact", "--last", last,
                                                 "--predicate", Self.controlCenterPredicate])
            let rp = runCommand("/usr/bin/log", ["show", "--style", "compact", "--last", last,
                                                 "--predicate", Self.replaydPredicate])
            let attributions = AttributionParser.last(in: cc)
            let lines = rp.split(separator: "\n").map(String.init)
            let filter = lines.reversed().lazy.compactMap(ShareFilterParser.parse).first
            let audio = lines.reversed().lazy.compactMap(ShareAudioParser.parse).first
            self?.queue.async {
                guard let self, self.liveLines == generation, let attributions else { return }
                self.state.attributions = attributions
                if attributions.contains(where: { $0.sensor == .screen }) {
                    self.state.shareFilter = self.state.shareFilter ?? filter
                    self.state.shareAudio = self.state.shareAudio ?? audio
                }
                self.publish()
            }
        }
    }

    private func streamRunning(_ running: Bool) {
        restarting = !running
        publish()
        if running { seed(last: "5m") }
    }

    /// A privacy dot on screen with no attribution logged for a while means the log is not
    /// telling us what we need.
    private func checkIndicators() {
        let dotShowing = Self.indicatorWindows() > 0
        if dotShowing && state.attributions.isEmpty {
            if mismatchSince == nil { mismatchSince = Date() }
        } else {
            mismatchSince = nil
        }
        publish()
    }

    private func publish() {
        let degraded = restarting || (mismatchSince.map { Date().timeIntervalSince($0) > 3 } ?? false)
        var next = state
        next.degraded = degraded
        if next != lastPublished {
            lastPublished = next
            onChange(next)
        }
    }

    private var lastPublished: ScreenShareState?

    /// WindowServer draws each privacy dot as a window named "StatusIndicator".
    static func indicatorWindows() -> Int {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return 0 }
        return list.filter {
            ($0[kCGWindowOwnerName as String] as? String) == "Window Server" &&
                ($0[kCGWindowName as String] as? String) == "StatusIndicator"
        }.count
    }
}
