import AppKit
import ApplicationServices
import PeepShowCore

/// Finds private browser windows by reading each watched app's windows through Accessibility.
/// A window created, retitled or closed rescans just that app; an app launch or quit, a settings
/// change or a poll rescans them all. Use from the main thread (AX observers run on the main run
/// loop). Never launches an app.
public final class PrivateWindowScanner: @unchecked Sendable {
    /// Rescans when a setting that changes what counts as private changes.
    public var settings: Settings {
        didSet {
            if settings.markers != oldValue.markers || settings.watchedApps != oldValue.watchedApps
                || settings.scanAllApps != oldValue.scanAllApps { scheduleRescan() }
        }
    }
    private let onChange: @Sendable ([PrivateWindow]) -> Void
    private var observers: [pid_t: AXObserver] = [:]
    private var watchedWindows: [pid_t: Set<CFHashCode>] = [:]
    /// The apps scanned, in the order the last full scan found them.
    private var apps: [NSRunningApplication] = []
    /// Each app's private windows from its last scan, with their elements for closing them.
    private var found: [pid_t: [(window: PrivateWindow, element: AXUIElement)]] = [:]
    private var current: [PrivateWindow]?
    /// Windows hidden by `hide`. Still in `found`, but not reported while they stay minimised.
    private var hidden = HiddenWindows()
    private var unseen: Set<String> = []
    private let sound = BrowserSound()
    /// Waiting for a coalesced rescan: these apps, or every app.
    private var pendingApps: Set<pid_t> = []
    private var pendingAll = false
    private var scheduled = false

    public init(settings: Settings, onChange: @escaping @Sendable ([PrivateWindow]) -> Void) {
        self.settings = settings
        self.onChange = onChange
        // For every element this process asks about: a hung app would otherwise block the main
        // thread for ~6 s per call.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
    }

    public func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.scheduleRescan() }
        }
        rescan()
    }

    /// Coalesces bursts into one scan of every app.
    public func scheduleRescan() {
        pendingAll = true
        scheduleRun()
    }

    /// Coalesces bursts of one app's AX notifications into one scan of that app.
    private func scheduleRescan(pid: pid_t) {
        pendingApps.insert(pid)
        scheduleRun()
    }

    private func scheduleRun() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            scheduled = false
            if pendingAll {
                rescan()
            } else {
                let pids = pendingApps
                pendingApps = []
                for app in apps where pids.contains(app.processIdentifier) { scan(app) }
                publish()
            }
        }
    }

    /// Scans every app now.
    public func rescan() {
        pendingAll = false
        pendingApps = []
        // Without Accessibility every AX call fails: skip the per-app work.
        guard AXIsProcessTrusted() else {
            apps = []
            found = [:]
            publish()
            return
        }
        let s = settings
        apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular && !app.isTerminated &&
                (s.scanAllApps || app.bundleIdentifier.map(s.watchedApps.contains) == true)
        }
        let pids = Set(apps.map(\.processIdentifier))
        for pid in observers.keys where !pids.contains(pid) { removeObserver(pid) }
        found = found.filter { pids.contains($0.key) }
        for app in apps { scan(app) }
        publish()
    }

    /// Re-reads one app's windows into `found`.
    private func scan(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        observe(pid: pid, app: appElement)
        var windows: [(PrivateWindow, AXUIElement)] = []
        for w in copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            watchDestroyed(w, pid: pid)
            let attributes = copy(w, [kAXTitleAttribute, kAXIdentifierAttribute])
            let title = attributes[0] as? String
            let identifier = attributes[1] as? String
            guard PrivateWindowMatcher.isPrivate(title: title, identifier: identifier, bundleID: app.bundleIdentifier,
                                                 markers: settings.markers)
                || hasToolbarBadge(w, bundleID: app.bundleIdentifier) else { continue }
            windows.append((PrivateWindow(bundleID: app.bundleIdentifier ?? "pid-\(pid)",
                                          appName: app.localizedName ?? "App",
                                          windowKey: identifier ?? "\(pid)-\(CFHash(w))",
                                          displayID: display(of: w)), w))
        }
        found[pid] = windows
        if let bundleID = app.bundleIdentifier { updateHidden(windows, bundleID: bundleID) }
    }

    /// Notes which of the windows we hid are still minimised, and gives the sound back once the
    /// app has none left.
    private func updateHidden(_ windows: [(window: PrivateWindow, element: AXUIElement)], bundleID: String) {
        var restored = false
        for (window, element) in windows {
            let id = window.identity
            guard hidden.isTracking(id) else { unseen.remove(id); continue }
            let state = hidden.update(id, minimized: copy(element, kAXMinimizedAttribute) as? Bool ?? false, now: Date())
            if state == .hidden { unseen.insert(id) } else { unseen.remove(id) }
            if state == .restored { restored = true }
        }
        hidden.keep(Set(windows.map(\.window.identity)), bundleID: bundleID)
        if restored, !hidden.hasAny(bundleID: bundleID) { sound.unmute([bundleID]) }
    }

    /// Only for the few browsers in `toolbarBadges`: walking the tree costs a few dozen AX calls.
    private func hasToolbarBadge(_ window: AXUIElement, bundleID: String?) -> Bool {
        guard let bundleID, let badge = PrivateWindowMatcher.toolbarBadges[bundleID] else { return false }
        return PrivateWindowMatcher.hasToolbarBadge(AXNode(element: window), badge: badge)
    }

    /// Every private window, hidden ones too.
    private var allFound: [PrivateWindow] { apps.flatMap { found[$0.processIdentifier] ?? [] }.map(\.window) }

    private func publish() {
        let windows = allFound.filter { !unseen.contains($0.identity) }
        guard windows != current else { return }
        current = windows
        onChange(windows)
    }

    private func observe(pid: pid_t, app: AXUIElement) {
        guard observers[pid] == nil else { return }
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, _, refcon in
            guard let refcon else { return }
            var pid: pid_t = 0
            let scanner = Unmanaged<PrivateWindowScanner>.fromOpaque(refcon).takeUnretainedValue()
            if AXUIElementGetPid(element, &pid) == .success {
                scanner.scheduleRescan(pid: pid)
            } else {
                scanner.scheduleRescan()
            }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        let added = [kAXWindowCreatedNotification, kAXTitleChangedNotification, kAXFocusedWindowChangedNotification,
                     kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification]
            .map { AXObserverAddNotification(observer, app, $0 as CFString, me) }
        // Not allowed yet (no Accessibility) or the app isn't ready: try again on the next scan.
        guard added.contains(.success) else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    /// The element and app of each private window found by the last scan.
    private var elements: [String: (element: AXUIElement, pid: pid_t)] {
        var byIdentity: [String: (element: AXUIElement, pid: pid_t)] = [:]
        for (pid, windows) in found {
            for w in windows { byIdentity[w.window.identity] = (w.element, pid) }
        }
        return byIdentity
    }

    /// Presses each window's close button. The app and its other windows stay open.
    public func close(_ windows: [PrivateWindow]) {
        let elements = elements
        for w in windows {
            guard let el = elements[w.identity]?.element,
                  let button = copy(el, kAXCloseButtonAttribute) else { continue }
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        }
        scheduleRescan()
    }

    /// Scans now, then closes every private window found: one that just opened is caught too.
    public func closeAll() {
        rescan()
        close(allFound)
    }

    /// Minimises each window and silences its browser's private windows. Nothing closes.
    public func hide(_ windows: [PrivateWindow]) {
        guard !windows.isEmpty else { return }
        sound.mute(Set(windows.map(\.bundleID)))
        let elements = elements
        for w in windows {
            guard let el = elements[w.identity]?.element else { continue }
            hidden.hide(w.identity, now: Date())
            // A full-screen window can't be minimised until it has left full screen.
            if copy(el, "AXFullScreen") as? Bool == true {
                AXUIElementSetAttributeValue(el, "AXFullScreen" as CFString, kCFBooleanFalse)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { Self.minimize(el) }
            } else {
                Self.minimize(el)
            }
        }
        scheduleRescan()
    }

    /// Scans now, then hides every private window found.
    public func hideAll() {
        rescan()
        hide(current ?? [])
    }

    private static func minimize(_ window: AXUIElement) {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
    }

    /// Asks to control the browsers with a private window, so `hide` can silence them. Call only
    /// when nobody else can see the screen.
    public func askForSound() {
        sound.askPermission(for: Set(allFound.map(\.bundleID)))
    }

    /// Kills each app that owns one of these windows at once, like `pkill -9`: no quit request,
    /// so no "close all tabs?" prompt can stop it.
    public func killApps(owning windows: [PrivateWindow]) {
        let elements = elements
        for pid in Set(windows.compactMap { elements[$0.identity]?.pid }) { kill(pid, SIGKILL) }
        scheduleRescan()
    }

    private func removeObserver(_ pid: pid_t) {
        watchedWindows[pid] = nil
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    /// Drops every observer so the next scan sets them up again, e.g. once Accessibility is granted.
    public func resetObservers() {
        for pid in Array(observers.keys) { removeObserver(pid) }
        watchedWindows.removeAll()
    }

    private func watchDestroyed(_ window: AXUIElement, pid: pid_t) {
        guard let observer = observers[pid], watchedWindows[pid, default: []].insert(CFHash(window)).inserted else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, me)
        AXObserverAddNotification(observer, window, kAXTitleChangedNotification as CFString, me)
    }

    private func copy(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    /// Several attributes in one round trip. A missing one comes back as an AX error value, which
    /// no cast below accepts; a failed call gives nils.
    private func copy(_ element: AXUIElement, _ attributes: [String]) -> [AnyObject?] {
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, [], &values) == .success,
              let list = values as [AnyObject]?, list.count == attributes.count else { return attributes.map { _ in nil } }
        return list
    }

    private func display(of window: AXUIElement) -> UInt32? {
        var origin = CGPoint.zero, size = CGSize.zero
        let frame = copy(window, [kAXPositionAttribute, kAXSizeAttribute])
        guard let p = frame[0], CFGetTypeID(p) == AXValueGetTypeID(),
              let s = frame[1], CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        let centre = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        guard CGGetDisplaysWithPoint(centre, 1, &id, &count) == .success, count > 0 else { return nil }
        return id
    }
}

/// An Accessibility element read lazily for `PrivateWindowMatcher.hasToolbarBadge`.
private struct AXNode: ChromeNode {
    let element: AXUIElement

    var role: String? { string(kAXRoleAttribute) }
    var title: String? { string(kAXTitleAttribute) }
    var children: [AXNode] {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return [] }
        return list.map(AXNode.init)
    }

    private func string(_ attribute: String) -> String? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value as? String : nil
    }
}
