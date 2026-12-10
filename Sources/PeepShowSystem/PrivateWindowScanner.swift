import AppKit
import ApplicationServices
import PeepShowCore

/// Finds private browser windows by reading each watched app's windows through Accessibility.
/// Rescans on window created / closed / retitled and on app launch / quit. Use from the main
/// thread (AX observers run on the main run loop). Never launches an app.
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
    private var current: [PrivateWindow]?
    /// The last scan's private windows, by identity, for closing or quitting them.
    private var found: [String: (element: AXUIElement, pid: pid_t)] = [:]
    private var pending = false

    public init(settings: Settings, onChange: @escaping @Sendable ([PrivateWindow]) -> Void) {
        self.settings = settings
        self.onChange = onChange
    }

    public func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.scheduleRescan() }
        }
        rescan()
    }

    /// Coalesces bursts of AX notifications into one scan.
    public func scheduleRescan() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.pending = false
            self?.rescan()
        }
    }

    public func rescan() {
        // Without Accessibility every AX call fails: skip the per-app work.
        guard AXIsProcessTrusted() else {
            found = [:]
            publish([])
            return
        }
        let s = settings
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular && !app.isTerminated &&
                (s.scanAllApps || app.bundleIdentifier.map(s.watchedApps.contains) == true)
        }
        let pids = Set(apps.map(\.processIdentifier))
        for pid in observers.keys where !pids.contains(pid) { removeObserver(pid) }

        var found: [PrivateWindow] = []
        var elements: [String: (element: AXUIElement, pid: pid_t)] = [:]
        for app in apps {
            let pid = app.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)
            // A hung app would otherwise block the main thread for ~6 s per call.
            AXUIElementSetMessagingTimeout(appElement, 0.25)
            observe(pid: pid, app: appElement)
            let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
            for w in windows {
                watchDestroyed(w, pid: pid)
                let title = copy(w, kAXTitleAttribute) as? String
                let identifier = copy(w, kAXIdentifierAttribute) as? String
                guard PrivateWindowMatcher.isPrivate(title: title, identifier: identifier, bundleID: app.bundleIdentifier,
                                                     markers: s.markers) else { continue }
                let window = PrivateWindow(bundleID: app.bundleIdentifier ?? "pid-\(pid)",
                                           appName: app.localizedName ?? "App",
                                           windowKey: identifier ?? "\(pid)-\(CFHash(w))",
                                           displayID: display(of: w))
                found.append(window)
                elements[window.identity] = (w, pid)
            }
        }
        self.found = elements
        publish(found)
    }

    private func publish(_ windows: [PrivateWindow]) {
        guard windows != current else { return }
        current = windows
        onChange(windows)
    }

    private func observe(pid: pid_t, app: AXUIElement) {
        guard observers[pid] == nil else { return }
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            Unmanaged<PrivateWindowScanner>.fromOpaque(refcon).takeUnretainedValue().scheduleRescan()
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        let added = [kAXWindowCreatedNotification, kAXTitleChangedNotification, kAXFocusedWindowChangedNotification]
            .map { AXObserverAddNotification(observer, app, $0 as CFString, me) }
        // Not allowed yet (no Accessibility) or the app isn't ready: try again on the next scan.
        guard added.contains(.success) else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    /// Presses each window's close button. The app and its other windows stay open.
    public func close(_ windows: [PrivateWindow]) {
        for w in windows {
            guard let el = found[w.identity]?.element,
                  let button = copy(el, kAXCloseButtonAttribute) else { continue }
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        }
        scheduleRescan()
    }

    /// Kills each app that owns one of these windows at once, like `pkill -9`: no quit request,
    /// so no "close all tabs?" prompt can stop it.
    public func killApps(owning windows: [PrivateWindow]) {
        for pid in Set(windows.compactMap { found[$0.identity]?.pid }) { kill(pid, SIGKILL) }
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

    private func display(of window: AXUIElement) -> UInt32? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let p = copy(window, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = copy(window, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        let centre = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        guard CGGetDisplaysWithPoint(centre, 1, &id, &count) == .success, count > 0 else { return nil }
        return id
    }
}
