import AppKit
import PeepShowCore
import PeepShowSystem

/// The menu bar item. While a screen is shared the menu bar may be visible to others, so the icon
/// looks idle and the menu never says "private".
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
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

    private var shownState: MenuIconState?

    func updateIcon() {
        let state = MenuIconState.from(model.decision, model.snapshot, missing: model.missing)
        guard state != shownState else { return }
        shownState = state
        let (glyph, tint): (IconArt.Glyph, NSColor?) = switch state {
        case .idle: (.idle, nil)
        case .live: (.live, nil)
        case .warning: (.warning, .systemRed)
        case .attention: (.idle, .systemYellow)
        case .blind: (.blind, .systemYellow)
        }
        let image = IconArt.menuGlyph(glyph)
        image.accessibilityDescription = "Peep Show"
        item.button?.image = image
        item.button?.contentTintColor = tint
    }

    func open() {
        item.button?.performClick(nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = model.snapshot
        let sharing = s.mayBeSeen
        menu.addItem(disabled(statusLine(sharing: sharing)))
        if s.screenDetectionDegraded { menu.addItem(disabled("Screen detection degraded")) }
        for permission in model.missing {
            let i = action(permission.menuTitle) { [model] in model.allow(permission) }
            // Plain while sharing: the menu may be seen.
            if !sharing {
                i.toolTip = permission.detail
                i.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Missing")?
                    .withSymbolConfiguration(.init(paletteColors: [.systemYellow]))
            }
            menu.addItem(i)
        }
        menu.addItem(.separator())
        if let until = model.settings.pauseEnd(now: Date()) {
            menu.addItem(disabled("Paused until \(until.formatted(date: .omitted, time: .shortened))"))
            menu.addItem(action("Resume") { [model] in model.pause(until: nil) })
        } else {
            for preset in PausePreset.allCases {
                menu.addItem(action(preset.menuTitle) { [model] in model.pause(until: preset.until(from: Date())) })
            }
        }
        if model.decision.level > .none {
            for choice in DismissChoice.allCases {
                menu.addItem(action(choice.title) { [model] in model.dismiss(choice) })
            }
        }
        if !sharing, !s.privateWindows.isEmpty {
            menu.addItem(action("Close Private Windows") { [model] in model.closeAllPrivateWindows() })
        }
        if !sharing, model.hasHiddenWindows {
            menu.addItem(action("Show Hidden Windows") { [model] in model.showHiddenWindows() })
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
        let live = model.snapshot.live
        return live.isEmpty ? "Nothing live" : Describe.live(live)
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    private func action(_ title: String, key: String = "", _ run: @escaping () -> Void) -> NSMenuItem {
        ClosureMenuItem(title: title, keyEquivalent: key, run: run)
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
