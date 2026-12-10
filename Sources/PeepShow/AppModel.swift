import AppKit
import Combine
import PeepShowCore
import PeepShowSystem
import os
import ServiceManagement

/// Debug-level only: not kept on disk, visible to `log stream --level debug` for checks.
private let log = Logger(subsystem: "com.jedwards.peepshow", category: "state")

/// Joins every monitor into one `Snapshot`, runs the warning rules and drives the banner.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: Snapshot = .empty
    @Published private(set) var decision: Decision = .quiet
    @Published private(set) var settings: Settings
    @Published private(set) var accessibilityGranted = AccessibilityPermission.isGranted
    @Published private(set) var loginItemProblem: String?

    let store: SettingsStore
    private var engine = WarningEngine()
    private let banner = WarningBanner()
    private var camera = false
    private var mic: [LiveSensor] = []
    private var screen = ScreenShareState()
    private var vnc = false
    private var privateWindows: [PrivateWindow] = []
    private var route: AudioRoute = .unknown
    private var monitors: [AnyObject] = []
    private var scanner: PrivateWindowScanner?
    private var pollTimer: Timer?
    private var pauseTimer: Timer?
    private var screenMonitor: ScreenShareMonitor?
    private var testUntil: Date?
    private var testLevel: Level = .full
    private var lastLiveCount = -1
    private var previousSnapshotLiveEmpty = true
    /// Called when the banner can't be shown safely and the menu should open instead.
    var openMenu: () -> Void = {}

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        self.settings = store.settings
        banner.onDismiss = { [weak self] in self?.dismiss() }
    }

    func start() {
        let cam = CameraMonitor { [weak self] on in onMain(self) { $0.camera = on; $0.refresh() } }
        let mic = MicMonitor { [weak self] live in onMain(self) { $0.mic = live; $0.refresh() } }
        let scr = ScreenShareMonitor { [weak self] s in onMain(self) { $0.screen = s; $0.refresh() } }
        let vnc = VNCMonitor { [weak self] on in onMain(self) { $0.vnc = on; $0.refresh() } }
        let route = AudioRouteMonitor { [weak self] r in onMain(self) { $0.route = r } }
        let store = self.store
        let scanner = PrivateWindowScanner(settings: { store.settings }) { [weak self] w in
            onMain(self) { $0.privateWindows = w; $0.refresh() }
        }
        monitors = [cam, mic, scr, vnc, route]
        screenMonitor = scr
        self.scanner = scanner
        cam.start(); mic.start(); scr.start(); vnc.start(); route.start()
        scanner.start()
        if !accessibilityGranted { AccessibilityPermission.request() }
        setStartAtLogin(settings.startAtLogin)
        schedulePauseEnd()
        // Accessibility can be granted at any time; notice it without a relaunch.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            onMain(self) { model in
                guard !model.accessibilityGranted, AccessibilityPermission.isGranted else { return }
                model.accessibilityGranted = true
                // Observers made before the grant never got their notifications.
                model.scanner?.resetObservers()
                model.scanner?.rescan()
            }
        }
    }

    func update(_ change: (inout Settings) -> Void) {
        var s = settings
        change(&s)
        store.settings = s
        settings = s
        scanner?.rescan()
        schedulePauseEnd()
        refresh()
    }

    func stop() { screenMonitor?.stop() }

    /// Nothing else changes when a pause runs out, so wake up then and re-check.
    private func schedulePauseEnd() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        guard let end = settings.pauseEnd(now: Date()) else { return }
        let t = Timer(fire: end.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in
            onMain(self) { $0.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        pauseTimer = t
    }

    /// Registers or removes the login item to match the setting.
    func setStartAtLogin(_ on: Bool) {
        let service = SMAppService.mainApp
        do {
            if on, service.status != .enabled { try service.register() }
            if !on, service.status == .enabled { try service.unregister() }
            loginItemProblem = service.status == .requiresApproval
                ? "Approve Peep Show in System Settings > General > Login Items." : nil
        } catch {
            loginItemProblem = "Couldn’t change the login item: \(error.localizedDescription)"
        }
        if settings.startAtLogin != on { update { $0.startAtLogin = on } }
    }

    func dismiss() {
        engine.dismiss()
        testUntil = nil
        refresh()
    }

    func pause(until: Date?) { update { $0.pausedUntil = until } }

    func testWarning(level: Level = .full) {
        testLevel = level
        testUntil = Date().addingTimeInterval(5)
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.1) { [weak self] in self?.refresh() }
    }

    private func refresh() {
        var live: [LiveSensor] = []
        let dots = screen.attributions
        if camera {
            let apps = dots.filter { $0.sensor == .camera }.map(\.app)
            live += apps.isEmpty ? [LiveSensor(sensor: .camera, app: nil)] : apps.map { LiveSensor(sensor: .camera, app: $0) }
        }
        live += mic
        live += dots.filter { $0.sensor == .screen }.map { LiveSensor(sensor: .screen, app: $0.app) }
        if vnc { live.append(LiveSensor(sensor: .vnc, app: nil)) }

        snapshot = Snapshot(live: live, privateWindows: privateWindows, shareFilter: screen.shareFilter,
                            shareAudio: screen.shareAudio, screenDetectionDegraded: screen.degraded)
        var next = engine.evaluate(snapshot, settings: settings, now: Date())
        if let until = testUntil, until > Date() {
            next = Decision(level: testLevel, reasons: [LiveSensor(sensor: .screen, app: "Test")],
                            privateWindows: [PrivateWindow(bundleID: "test", appName: "Test", windowKey: "test", displayID: nil)])
        }
        let previous = decision
        // Something just went live: look for private windows now, not at the next poll.
        if previousSnapshotLiveEmpty && !snapshot.live.isEmpty { scanner?.scheduleRescan() }
        previousSnapshotLiveEmpty = snapshot.live.isEmpty
        if next.level != previous.level || snapshot.live.count != (self.lastLiveCount) {
            log.debug("level=\(String(describing: next.level), privacy: .public) live=\(self.snapshot.live.count, privacy: .public) private=\(self.snapshot.privateWindows.count, privacy: .public) ax=\(self.accessibilityGranted, privacy: .public)")
            lastLiveCount = snapshot.live.count
        }
        decision = next
        pollWhileLive()
        present(next, previous: previous)
    }

    private func present(_ d: Decision, previous: Decision) {
        guard d.level > .none else {
            banner.hide()
            return
        }
        let screens = NSScreen.screens.compactMap(\.displayID)
        let placement = BannerPlacement.place(decision: d, snapshot: snapshot, settings: settings,
                                              activeDisplays: screens, mainDisplay: CGMainDisplayID())
        if case .menuOnly = placement {
            banner.hide()
        } else {
            banner.show(d, placement: placement, style: settings.style(for: d.level))
        }
        // Alert once per new situation, not on every refresh.
        let isNew = previous.level < d.level || !Set(d.reasons).isSubset(of: Set(previous.reasons))
            || !Set(d.privateWindows).isSubset(of: Set(previous.privateWindows))
        guard isNew else { return }
        if let plan = PrivateWindowActions.plan(decision: d, previous: previous, settings: settings) {
            switch plan.action {
            case .closeWindows: scanner?.close(plan.windows)
            case .quitApp: scanner?.quitApps(owning: plan.windows)
            case .none: break
            }
        }
        let output = AlertOutputChooser.choose(level: d.level, settings: settings, route: route, snapshot: snapshot)
        Alerts.fire(output, soundName: settings.soundName)
        if case .menuOnly = placement {
            Alerts.fire(.haptic, soundName: settings.soundName)
            // The menu runs its own tracking loop; don't run it inside refresh().
            DispatchQueue.main.async { [weak self] in self?.openMenu() }
        }
    }

    /// Accessibility events can be missed; while anything is live, rescan every few seconds.
    private func pollWhileLive() {
        if snapshot.live.isEmpty {
            pollTimer?.invalidate()
            pollTimer = nil
        } else if pollTimer == nil {
            pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                onMain(self) { $0.scanner?.rescan() }
            }
        }
    }
}

/// Runs `f` with `object` on the main actor, in order, from any thread. Does nothing if it's gone.
nonisolated func onMain<T: AnyObject & Sendable>(_ object: T?, _ f: @escaping @MainActor @Sendable (T) -> Void) {
    guard let object else { return }
    DispatchQueue.main.async { MainActor.assumeIsolated { f(object) } }
}

extension NSScreen {
    var displayID: UInt32? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 }
}

/// Human names for what's live, e.g. "Screen shared by zoom.us".
enum Describe {
    static func appName(_ bundleID: String?) -> String {
        guard let id = bundleID else { return "an app" }
        if id == "System" { return "macOS" }
        if id == "Test" { return "Test" }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return id
    }

    static func reason(_ l: LiveSensor) -> String {
        switch l.sensor {
        case .screen: "Screen shared by \(appName(l.app))"
        case .vnc: "Screen Sharing connected"
        case .camera: l.app == nil ? "Camera on" : "Camera on: \(appName(l.app))"
        case .mic: l.app == nil ? "Mic on" : "Mic on: \(appName(l.app))"
        }
    }

    static func reasons(_ d: Decision) -> String {
        var seen = Set<String>()
        return d.reasons.map(reason).filter { seen.insert($0).inserted }.joined(separator: " · ")
    }

    static func windows(_ d: Decision) -> String {
        var seen = Set<String>()
        return d.privateWindows.map(\.appName).filter { seen.insert($0).inserted }.joined(separator: ", ")
    }
}
