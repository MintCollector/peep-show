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
    /// What the rules decided. The test banner is shown over it, never mixed in.
    @Published private(set) var decision: Decision = .quiet
    @Published private(set) var settings: Settings
    @Published private(set) var accessibilityGranted = AccessibilityPermission.isGranted
    /// What macOS hasn't allowed, shown in yellow in the menu bar, the menu and Settings.
    @Published private(set) var missing: [Permission] = []
    @Published private(set) var loginItemProblem: String?
    @Published private(set) var hotKeyProblem: String?
    /// While Settings records a new shortcut, the old one is off so the recorder sees the keys.
    var recordingShortcut = false {
        didSet { updateHotKey() }
    }

    let store: SettingsStore
    private var engine = WarningEngine()
    private let banner = WarningBanner()
    private var inputs = SensorInputs()
    private var route: AudioRoute = .unknown
    /// When the current warning appeared or last got louder, for escalation.
    private var shownSince: Date?
    private var test: (level: Level, until: Date)?
    private var testShowing: Bool { (test?.until ?? .distantPast) > Date() }
    private let hotKey = HotKey()
    private var monitors: [AnyObject] = []
    private var screenMonitor: ScreenShareMonitor?
    private var scanner: PrivateWindowScanner?
    private var pollTimer: Timer?
    /// The one wake-up for anything that changes with time alone: a camera's wait, a pause,
    /// the test banner, an escalation, a five-minute dismissal.
    private var wakeTimer: Timer?
    /// Called when the banner can't be shown safely and the menu should open instead.
    var openMenu: () -> Void = {}

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        self.settings = store.settings
        banner.onDismiss = { [weak self] in self?.dismiss($0) }
        banner.onClose = { [weak self] in self?.closeFromBanner() }
        banner.onHide = { [weak self] in self?.hideFromBanner() }
    }

    func start() {
        let cam = CameraMonitor { [weak self] on in onMain(self) { $0.inputs.cameraSince = on ? Date() : nil; $0.refresh() } }
        let mic = MicMonitor { [weak self] live in onMain(self) { $0.inputs.mic = live; $0.refresh() } }
        let scr = ScreenShareMonitor { [weak self] s in onMain(self) { $0.inputs.screen = s; $0.refresh() } }
        let vnc = VNCMonitor { [weak self] on in onMain(self) { $0.inputs.vnc = on; $0.refresh() } }
        let route = AudioRouteMonitor { [weak self] r in onMain(self) { $0.route = r } }
        let scanner = PrivateWindowScanner(settings: settings) { [weak self] w in
            onMain(self) { $0.inputs.privateWindows = w; $0.refresh() }
        }
        monitors = [cam, mic, vnc, route]
        screenMonitor = scr
        self.scanner = scanner
        cam.start(); mic.start(); scr.start(); vnc.start(); route.start()
        scanner.start()
        if !accessibilityGranted { AccessibilityPermission.request() }
        syncLoginItem()
        updateHotKey()
        checkMissing()
        refresh()
        // Permissions can be granted or revoked at any time; notice both without a relaunch.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            onMain(self) { $0.checkAccessibility(); $0.checkMissing() }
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
            inputs.privateWindows = []
            Self.notify(title: "Peep Show can’t see browser windows",
                        body: "Accessibility was turned off. Allow it again in System Settings > Privacy & Security.")
        }
        refresh()
    }

    func checkMissing() {
        let now = Permission.allCases.filter {
            switch $0 {
            case .accessibility: !accessibilityGranted
            // `unknown` means macOS can't say, so there's nothing to fix.
            case .audioCapture: [.notAsked, .denied].contains(SoundSetup.wholeBrowser)
            case .loginItem: settings.startAtLogin && SMAppService.mainApp.status == .requiresApproval
            }
        }
        if now != missing { missing = now }
    }

    /// Asks for a permission, or opens its page in System Settings when macOS won't ask again.
    func allow(_ permission: Permission) {
        switch permission {
        case .accessibility: AccessibilityPermission.openSettings()
        case .audioCapture where SoundSetup.wholeBrowser == .denied: SoundSetup.openAudioSettings()
        case .audioCapture: SoundSetup.askWholeBrowser { [weak self] in onMain(self) { $0.checkMissing() } }
        case .loginItem: SMAppService.openSystemSettingsLoginItems()
        }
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

    /// Closes every private window now (the panic hotkey).
    func closeAllPrivateWindows() {
        scanner?.closeAll()
    }

    /// The banner's Close Windows button: closes them, then dismisses the banner, which could
    /// otherwise cover a browser's "close these tabs?" prompt. A window that stays open after that
    /// doesn't bring it back; a new one does.
    private func closeFromBanner() {
        guard !testShowing else { return }
        closeAllPrivateWindows()
        dismiss()
    }

    /// The banner's Hide button: hides and silences every private window, then dismisses.
    /// Bringing a window back warns again.
    private func hideFromBanner() {
        guard !testShowing else { return }
        scanner?.hideAll()
        dismiss()
    }

    private func updateHotKey() {
        guard settings.panicHotkey, !recordingShortcut else {
            hotKey.unregister()
            if !recordingShortcut { hotKeyProblem = nil }
            return
        }
        let shortcut = settings.panicShortcut
        let ok = hotKey.register(shortcut) { [weak self] in self?.closeAllPrivateWindows() }
        hotKeyProblem = ok ? nil : "\(shortcut.display) is taken by another app. Pick another."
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
        if s.panicHotkey != old.panicHotkey || s.panicShortcut != old.panicShortcut { updateHotKey() }
        refresh()
    }

    func stop() {
        // Don't leave windows stranded out of view, unless bringing them back could show them.
        if !snapshot.mayBeSeen { scanner?.restoreAll() }
        screenMonitor?.stop()
    }

    var hasHiddenWindows: Bool { scanner?.hasHidden ?? false }
    func showHiddenWindows() { scanner?.showHidden() }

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

    func dismiss(_ choice: DismissChoice = .untilNextTime) {
        // Dismissing the test banner ends the test only; a real warning beneath stays.
        if testShowing {
            test = nil
        } else {
            engine.dismiss(until: choice.until(from: Date()))
        }
        refresh()
    }

    func pause(until: Date?) { update { $0.pausedUntil = until } }

    func testWarning(level: Level = .full) {
        test = (level, Date().addingTimeInterval(5))
        refresh()
        alert(level)
    }

    private func refresh() {
        let now = Date()
        let old = snapshot
        let new = inputs.snapshot(settings: settings, now: now)
        // Assign only on change: every @Published write redraws the menu bar icon and Settings.
        if new != old { snapshot = new }
        let next = engine.evaluate(snapshot, settings: settings, now: now)
        let previous = decision
        if next != previous { decision = next }
        // Something just went live: look for private windows now, not at the next poll.
        if old.live.isEmpty && !snapshot.live.isEmpty { scanner?.scheduleRescan() }
        if next.level != previous.level || snapshot.live.count != old.live.count {
            log.debug("level=\(String(describing: next.level), privacy: .public) live=\(self.snapshot.live.count, privacy: .public) private=\(self.snapshot.privateWindows.count, privacy: .public) ax=\(self.accessibilityGranted, privacy: .public)")
        }
        trackEscalation(previous: previous, now: now)
        showBanner()
        act(next, previous: previous)
        pollWhileLive()
        scheduleWake(now: now)
    }

    private func showBanner() {
        if let test, testShowing {
            show(.test, level: test.level, windowDisplay: nil)
        } else if decision.level > .none {
            show(BannerContent(decision), level: decision.level, windowDisplay: decision.privateWindows.first?.displayID)
        } else {
            banner.hide()
        }
    }

    private func show(_ content: BannerContent, level: Level, windowDisplay: UInt32?) {
        let placement = placement(windowDisplay: windowDisplay)
        guard case .display = placement else { return banner.hide() }
        banner.show(content, placement: placement, style: settings.style(for: level), look: settings.look(for: level))
    }

    private func placement(windowDisplay: UInt32?) -> BannerPlacement {
        BannerPlacement.place(windowDisplay: windowDisplay, snapshot: snapshot, settings: settings,
                              activeDisplays: NSScreen.screens.compactMap(\.displayID), mainDisplay: CGMainDisplayID())
    }

    private func alert(_ level: Level) {
        let output = AlertOutputChooser.choose(level: level, settings: settings, route: route, snapshot: snapshot)
        Alerts.fire(output, soundName: settings.soundName)
    }

    /// Starts the escalation clock when a warning appears or gets louder, stops it when quiet, and
    /// runs the escalation once it's due.
    private func trackEscalation(previous: Decision, now: Date) {
        if decision.level == .none {
            shownSince = nil
        } else if previous.level < decision.level {
            shownSince = now
        }
        let style = settings.style(for: decision.level)
        guard let action = Escalation.due(shownSince: shownSince, now: now, style: style) else { return }
        perform(action, on: decision.privateWindows)
        shownSince = now // try again later if the window survives
    }

    /// Wakes up at the next moment the answer can change with no new input.
    private func scheduleWake(now: Date) {
        wakeTimer?.invalidate()
        wakeTimer = nil
        let style = settings.style(for: decision.level)
        let times = [inputs.nextChange(settings: settings, now: now), test?.until, engine.dismissedUntil,
                     decision.level > .none ? Escalation.dueAt(shownSince: shownSince, style: style) : nil]
        guard let at = times.compactMap({ $0 }).filter({ $0 > now }).min() else { return }
        let t = Timer(fire: at, interval: 0, repeats: false) { [weak self] _ in onMain(self) { $0.refresh() } }
        RunLoop.main.add(t, forMode: .common)
        wakeTimer = t
    }

    private func perform(_ action: PrivateWindowAction, on windows: [PrivateWindow]) {
        switch action {
        case .hideWindows: scanner?.hide(windows)
        case .closeWindows: scanner?.close(windows)
        case .quitApp: scanner?.killApps(owning: windows)
        case .none: break
        }
    }

    /// Alerts and actions for real warnings only, once per new situation.
    private func act(_ d: Decision, previous: Decision) {
        guard d.level > .none, d.isNew(since: previous) else { return }
        if let plan = PrivateWindowActions.plan(decision: d, previous: previous, settings: settings) {
            perform(plan.action, on: plan.windows)
        }
        alert(d.level)
        if case .menuOnly = placement(windowDisplay: d.privateWindows.first?.displayID) {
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

extension Permission {
    var title: String {
        switch self {
        case .accessibility: "Accessibility"
        case .audioCapture: "System Audio Recording"
        case .loginItem: "Start at login"
        }
    }

    /// What doesn't work without it.
    var detail: String {
        switch self {
        case .accessibility: "Peep Show can’t see browser windows, so it can’t warn you."
        case .audioCapture: "Hiding a window mutes your whole Mac instead of just the browser. Nothing is recorded."
        case .loginItem: "Peep Show won’t start by itself until you approve it in Login Items."
        }
    }

    /// What it's for.
    var purpose: String {
        switch self {
        case .accessibility: "Reads browser window titles to spot private ones."
        case .audioCapture: "Mutes just the browser when a window is hidden."
        case .loginItem: "Starts Peep Show quietly in the menu bar."
        }
    }

    /// Says nothing about private windows: the menu may be seen in a share.
    var menuTitle: String { "Allow \(title)…" }

    var symbol: String {
        switch self {
        case .accessibility: "hand.raised.fill"
        case .audioCapture: "speaker.slash.fill"
        case .loginItem: "power"
        }
    }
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
