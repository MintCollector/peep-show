import AppKit
import CoreGraphics
import Foundation
import PeepShowCore

/// Watches Control Center's privacy-dot log (which sensor, which app) and replayd's capture log
/// (which display, whole screen or windows, with or without sound). Both are undocumented.
public final class ScreenShareMonitor: @unchecked Sendable {
    public static let controlCenterPredicate = "process == \"ControlCenter\" AND category == \"sensor-indicators\" " +
        "AND eventMessage BEGINSWITH \"Active activity attributions changed\""
    public static let replaydPredicate = "process == \"replayd\" AND (eventMessage CONTAINS \"SLContentFilter initWithDisplay\" " +
        "OR eventMessage CONTAINS \"audioEnabled=\")"

    private let onChange: @Sendable (ScreenShareState) -> Void
    private let queue = DispatchQueue(label: "peepshow.screen")
    private var reducer = ScreenShareReducer()
    private var state: ScreenShareState { reducer.state }
    private var liveLines = 0
    private var seeding = false
    private var seedAgain = false
    private var restarting = false
    private var mismatchSince: Date?
    private var streams: [LogStream] = []
    private var timer: DispatchSourceTimer?

    public init(onChange: @escaping @Sendable (ScreenShareState) -> Void) {
        self.onChange = onChange
    }

    public var controlCenterStream: LogStream? { streams.first }

    public func start() {
        Self.killOrphans()
        let cc = LogStream(predicate: Self.controlCenterPredicate,
                           onLine: { [weak self] line in self?.queue.async { self?.controlCenter(line) } },
                           onRunningChange: { [weak self] running in self?.queue.async { self?.streamRunning(running) } })
        let rp = LogStream(predicate: Self.replaydPredicate,
                           onLine: { [weak self] line in self?.queue.async { self?.replayd(line) } },
                           onRunningChange: { _ in })
        streams = [cc, rp]
        cc.start()
        rp.start()
        seed(since: SeedWindow.start(boot: Self.bootTime(), controlCenterLaunch: Self.controlCenterLaunch(), now: Date()))
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 3, repeating: 3)
        t.setEventHandler { [weak self] in self?.checkIndicators() }
        t.resume()
        timer = t
    }

    public func stop() {
        streams.forEach { $0.stop() }
        timer?.cancel()
    }

    private func controlCenter(_ line: String) {
        guard let a = AttributionParser.parse(line) else { return }
        liveLines += 1
        reducer.attributions(a)
        publish()
    }

    private func replayd(_ line: String) {
        if let f = ShareFilterParser.parse(line) {
            reducer.filter(f)
            publish()
        } else if let audio = ShareAudioParser.parse(line) {
            reducer.audio(audio)
            publish()
        }
    }

    /// Reads recent history, so a share that was already running (at launch, or while the stream
    /// was down) is seen. Live lines that arrived meanwhile win. One seed at a time. Runs on `queue`.
    private func seed(since: Date) {
        guard !seeding else { seedAgain = true; return }
        seeding = true
        let generation = liveLines
        let start = Self.logTime.string(from: since)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let cc = runCommand("/usr/bin/log", ["show", "--style", "compact", "--start", start,
                                                 "--predicate", Self.controlCenterPredicate])
            let attributions = AttributionParser.last(in: cc)
            var filter: ShareFilter?, audio: Bool?
            // replayd's history is only worth reading when a share is on.
            if attributions?.contains(where: { $0.sensor == .screen }) == true {
                let rp = runCommand("/usr/bin/log", ["show", "--style", "compact", "--start", start,
                                                     "--predicate", Self.replaydPredicate])
                let lines = rp.split(separator: "\n").map(String.init)
                filter = lines.reversed().lazy.compactMap(ShareFilterParser.parse).first
                audio = lines.reversed().lazy.compactMap(ShareAudioParser.parse).first
            }
            self?.queue.async {
                guard let self else { return }
                self.seeding = false
                if self.liveLines == generation, let attributions {
                    self.reducer.seed(attributions: attributions, filter: filter, audio: audio)
                    self.publish()
                }
                if self.seedAgain {
                    self.seedAgain = false
                    self.seed(since: max(Date().addingTimeInterval(-300), since))
                }
            }
        }
    }

    /// Streams from an earlier run that was killed or crashed keep running until they write.
    static func killOrphans() {
        let ps = runCommand("/bin/ps", ["-axo", "pid=,ppid=,command="])
        for pid in OrphanStreams.pids(psOutput: ps, predicates: [controlCenterPredicate, replaydPredicate]) {
            kill(pid, SIGTERM)
        }
    }

    static let logTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func bootTime() -> Date {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else { return Date().addingTimeInterval(-86_400) }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }

    static func controlCenterLaunch() -> Date? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlcenter").first?.launchDate
    }

    private func streamRunning(_ running: Bool) {
        restarting = !running
        publish()
        if running {
            let boundary = SeedWindow.start(boot: Self.bootTime(), controlCenterLaunch: Self.controlCenterLaunch(), now: Date())
            seed(since: max(Date().addingTimeInterval(-300), boundary))
        }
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
