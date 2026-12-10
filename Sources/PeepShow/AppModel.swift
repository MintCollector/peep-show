import AppKit
import Combine
import PeepShowCore
import PeepShowSystem
import os
import ServiceManagement
@preconcurrency import UserNotifications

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
    /// When the camera came on; nil while it's off.
    private var cameraSince: Date?
    /// What the rules decided, before any test banner is laid over it.
    private var real: Decision = .quiet
    private var realShownSince: Date?
    private var escalationTimer: Timer?
    private let hotKey = HotKey()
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
    private var test: (level: Level, until: Date)?
    private var testShowing: Bool { (test?.until ?? .distantPast) > Date() }
    /// Called when the banner can't be shown safely and the menu should open instead.
    var openMenu: () -> Void = {}

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        self.settings = store.settings
        banner.onDismiss = { [weak self] in self?.dismiss() }
    }

    func start() {
        let cam = CameraMonitor { [weak self] on in onMain(self) { $0.cameraChanged(on) } }
        let mic = MicMonitor { [weak self] live in onMain(self) { $0.mic = live; $0.refresh() } }
        let scr = ScreenShareMonitor { [weak self] s in onMain(self) { $0.screen = s; $0.refresh() } }
        let vnc = VNCMonitor { [weak self] on in onMain(self) { $0.vnc = on; $0.refresh() } }
        let route = AudioRouteMonitor { [weak self] r in onMain(self) { $0.route = r } }
        let scanner = PrivateWindowScanner(settings: settings) { [weak self] w in
            onMain(self) { $0.privateWindows = w; $0.refresh() }
        }
        monitors = [cam, mic, vnc, route]
        screenMonitor = scr
        self.scanner = scanner
        cam.start(); mic.start(); scr.start(); vnc.start(); route.start()
        scanner.start()
        if !accessibilityGranted { AccessibilityPermission.request() }
        syncLoginItem()
        schedulePauseEnd()
        updateHotKey()
        // Accessibility can be granted or revoked at any time; notice both without a relaunch.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            onMain(self) { $0.checkAccessibility() }
        }
    }

    private func checkAccessibility() {
        let granted = AccessibilityPermission.isGranted
        guard granted != accessibilityGranted else { return }
        accessibilityGranted = granted
        if granted {
            // Observers made before the grant never got their notifications.
            scanner?.resetObservers()
            scanner?.rescan()
        } else {
            privateWindows = []
            Self.notify(title: "Peep Show can’t see browser windows",
                        body: "Accessibility was turned off. Allow it again in System Settings > Privacy & Security.")
        }
        refresh()
    }

    static func notify(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private func cameraChanged(_ on: Bool) {
        cameraSince = on ? Date() : nil
        refresh()
        // An unnamed camera waits for its app's name; re-check once the wait is over.
        if on, !settings.ignoredApps.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + CameraSensor.grace + 0.1) { [weak self] in self?.refresh() }
        }
    }

    /// Closes every private window now (the panic hotkey).
    func closeAllPrivateWindows() {
        scanner?.rescan()
        scanner?.close(privateWindows)
    }

    private func updateHotKey() {
        if settings.panicHotkey {
            hotKey.register { [weak self] in self?.closeAllPrivateWindows() }
        } else {
            hotKey.unregister()
        }
    }

    /// Sets the login item up once. After that the setting follows System Settings, so removing
    /// Peep Show there sticks.
    private func syncLoginItem() {
        let key = "loginItemSetUp"
        if !UserDefaults.standard.bool(forKey: key) {
            UserDefaults.standard.set(true, forKey: key)
            setStartAtLogin(settings.startAtLogin)
            return
        }
        let status = SMAppService.mainApp.status
        let enabled = status == .enabled || status == .requiresApproval
        if enabled != settings.startAtLogin { update { $0.startAtLogin = enabled } }
    }

    func update(_ change: (inout Settings) -> Void) {
        let old = settings
        var s = old
        change(&s)
        guard s != old else { return }
        store.settings = s
        settings = s
        scanner?.settings = s
        if s.pausedUntil != old.pausedUntil { schedulePauseEnd() }
        if s.panicHotkey != old.panicHotkey { updateHotKey() }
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
            let enabled = service.status == .enabled
            if on, !enabled { try service.register() }
            if !on, enabled { try service.unregister() }
            loginItemProblem = service.status == .requiresApproval
                ? "Approve Peep Show in System Settings > General > Login Items." : nil
        } catch {
            loginItemProblem = "Couldn’t change the login item: \(error.localizedDescription)"
        }
        if settings.startAtLogin != on { update { $0.startAtLogin = on } }
    }

    func dismiss() {
        // Dismissing the test banner ends the test only; a real warning beneath stays.
        if testShowing {
            test = nil
        } else {
            engine.dismiss()
        }
        refresh()
    }

    func pause(until: Date?) { update { $0.pausedUntil = until } }

    func testWarning(level: Level = .full) {
        test = (level, Date().addingTimeInterval(5))
        refresh()
        alert(level)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.1) { [weak self] in self?.refresh() }
    }

    private func refresh() {
        var live: [LiveSensor] = []
        let dots = screen.attributions
        live += CameraSensor.live(on: cameraSince != nil, since: cameraSince, attributions: dots,
                                  ignoredApps: settings.ignoredApps, now: Date())
        live += mic
        live += dots.filter { $0.sensor == .screen }.map { LiveSensor(sensor: .screen, app: $0.app) }
        if vnc { live.append(LiveSensor(sensor: .vnc, app: nil)) }

        let old = snapshot
        let new = Snapshot(live: live, privateWindows: privateWindows, shareFilter: screen.shareFilter,
                           shareAudio: screen.shareAudio, screenDetectionDegraded: screen.degraded)
        // Assign only on change: every @Published write redraws the menu bar icon and Settings.
        if new != old { snapshot = new }
        let realNext = engine.evaluate(snapshot, settings: settings, now: Date())
        var next = realNext
        if let test, testShowing {
            next = Decision(level: test.level, reasons: [LiveSensor(sensor: .screen, app: "Test")],
                            privateWindows: [PrivateWindow(bundleID: "test", appName: "Test", windowKey: "test", displayID: nil)])
        }
        let previous = decision
        // Something just went live: look for private windows now, not at the next poll.
        if old.live.isEmpty && !snapshot.live.isEmpty { scanner?.scheduleRescan() }
        if next.level != previous.level || snapshot.live.count != old.live.count {
            log.debug("level=\(String(describing: next.level), privacy: .public) live=\(self.snapshot.live.count, privacy: .public) private=\(self.snapshot.privateWindows.count, privacy: .public) ax=\(self.accessibilityGranted, privacy: .public)")
        }
        if next != previous { decision = next }
        pollWhileLive()
        let previousReal = real
        real = realNext
        trackEscalation(previous: previousReal)
        show(next)
        act(realNext, previous: previousReal)
    }

    private func show(_ d: Decision) {
        guard d.level > .none else {
            banner.hide()
            return
        }
        let placement = placement(for: d)
        if case .menuOnly = placement {
            banner.hide()
        } else {
            banner.show(d, placement: placement, style: settings.style(for: d.level))
        }
    }

    private func placement(for d: Decision) -> BannerPlacement {
        BannerPlacement.place(decision: d, snapshot: snapshot, settings: settings,
                              activeDisplays: NSScreen.screens.compactMap(\.displayID), mainDisplay: CGMainDisplayID())
    }

    private func alert(_ level: Level) {
        let output = AlertOutputChooser.choose(level: level, settings: settings, route: route, snapshot: snapshot)
        Alerts.fire(output, soundName: settings.soundName)
    }

    /// Starts the escalation clock when a real warning appears or gets louder; stops it when quiet.
    private func trackEscalation(previous: Decision) {
        if real.level == .none {
            realShownSince = nil
        } else if previous.level < real.level {
            realShownSince = Date()
        }
        scheduleEscalation()
    }

    /// One wake-up for when the current warning's escalation falls due, if it has one.
    private func scheduleEscalation() {
        escalationTimer?.invalidate()
        escalationTimer = nil
        let style = settings.style(for: real.level)
        guard real.level > .none, style.escalation != .none, let since = realShownSince else { return }
        let t = Timer(fire: since.addingTimeInterval(TimeInterval(style.escalateAfter)), interval: 0, repeats: false) { [weak self] _ in
            onMain(self) { $0.escalateIfDue() }
        }
        RunLoop.main.add(t, forMode: .common)
        escalationTimer = t
    }

    private func escalateIfDue() {
        if let action = Escalation.due(shownSince: realShownSince, now: Date(), style: settings.style(for: real.level)) {
            perform(action, on: real.privateWindows)
            realShownSince = Date() // try again later if the window survives
        }
        scheduleEscalation()
    }

    private func perform(_ action: PrivateWindowAction, on windows: [PrivateWindow]) {
        switch action {
        case .closeWindows: scanner?.close(windows)
        case .quitApp: scanner?.killApps(owning: windows)
        case .none: break
        }
    }

    /// Alerts and actions for real warnings only, once per new situation.
    private func act(_ d: Decision, previous: Decision) {
        guard d.level > .none else { return }
        // Alert once per new situation, not on every refresh.
        let isNew = previous.level < d.level || !Set(d.reasons).isSubset(of: Set(previous.reasons))
            || !Set(d.privateWindows).isSubset(of: Set(previous.privateWindows))
        guard isNew else { return }
        if let plan = PrivateWindowActions.plan(decision: d, previous: previous, settings: settings) {
            perform(plan.action, on: plan.windows)
        }
        alert(d.level)
        if case .menuOnly = placement(for: d) {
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

    /// What's live, once each: "Screen shared by zoom.us · Mic on".
    static func live(_ sensors: [LiveSensor]) -> String {
        unique(sensors.map(reason)).joined(separator: " · ")
    }

    static func reasons(_ d: Decision) -> String { live(d.reasons) }

    static func windows(_ d: Decision) -> String {
        unique(d.privateWindows.map(\.appName)).joined(separator: ", ")
    }

    private static func unique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }
}
