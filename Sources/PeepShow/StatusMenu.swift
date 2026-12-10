import AppKit
import PeepShowCore
import PeepShowSystem

/// The menu bar item. While a screen is shared the menu bar may be visible to others, so the icon
/// looks idle and the menu never says "private".
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let model: AppModel
    var openSettings: () -> Void = {}

    init(model: AppModel) {
        self.model = model
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        updateIcon()
    }

    func updateIcon() {
        let state = MenuIconState.from(model.decision, model.snapshot, canSee: model.accessibilityGranted)
        let (symbol, tint): (String, NSColor?) = switch state {
        case .idle: ("eye", nil)
        case .live: ("eye.fill", nil)
        case .warning: ("exclamationmark.triangle.fill", .systemRed)
        case .blind: ("eye.trianglebadge.exclamationmark", .systemOrange)
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Peep Show")
        image?.isTemplate = tint == nil
        item.button?.image = image
        item.button?.contentTintColor = tint
    }

    func open() {
        item.button?.performClick(nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = model.snapshot
        // Degraded detection: a share may be live, so keep the menu neutral too.
        let sharing = s.isSharingScreen || s.screenDetectionDegraded
        menu.addItem(disabled(statusLine(sharing: sharing)))
        if s.screenDetectionDegraded { menu.addItem(disabled("Screen detection degraded")) }
        if !model.accessibilityGranted {
            if !sharing { menu.addItem(disabled("Can’t see browser windows")) }
            menu.addItem(action("Grant Accessibility…") { AccessibilityPermission.openSettings() })
        }
        menu.addItem(.separator())
        if let until = model.settings.pausedUntil, until > Date() {
            menu.addItem(disabled("Paused until \(until.formatted(date: .omitted, time: .shortened))"))
            menu.addItem(action("Resume") { [model] in model.pause(until: nil) })
        } else {
            menu.addItem(action("Pause for 15 Minutes") { [model] in model.pause(until: Date().addingTimeInterval(15 * 60)) })
            menu.addItem(action("Pause for 1 Hour") { [model] in model.pause(until: Date().addingTimeInterval(3600)) })
            menu.addItem(action("Pause Until Tomorrow") { [model] in
                model.pause(until: Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)))
            })
        }
        if model.decision.level > .none { menu.addItem(action(sharing ? "Dismiss" : "Dismiss Warning") { [model] in model.dismiss() }) }
        if !sharing, !model.privateWindowsEmpty {
            menu.addItem(action("Close Private Windows") { [model] in model.closeAllPrivateWindows() })
        }
        menu.addItem(.separator())
        menu.addItem(action("Test Warning") { [model] in model.testWarning() })
        menu.addItem(action("Settings…", key: ",") { [weak self] in self?.openSettings() })
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Peep Show", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func statusLine(sharing: Bool) -> String {
        let d = model.decision
        if sharing { return "Meeting live" }
        if d.level > .none { return "Warning: \(Describe.reasons(d))" }
        let live = model.snapshot.live.map(Describe.reason)
        return live.isEmpty ? "Nothing live" : live.joined(separator: " · ")
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    private func action(_ title: String, key: String = "", _ run: @escaping () -> Void) -> NSMenuItem {
        let i = ClosureMenuItem(title: title, keyEquivalent: key, run: run)
        return i
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void

    init(title: String, keyEquivalent: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: keyEquivalent)
        target = self
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { run() }
}
