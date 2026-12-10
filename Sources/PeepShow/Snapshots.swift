import AppKit
import PeepShowCore
import SwiftUI

/// `PEEPSHOW_SNAPSHOT_DIR=… PeepShow` renders every Settings pane in light and dark mode to PNGs
/// and quits. The real window is hidden from screen capture, so this is how to look at it.
@MainActor
enum Snapshots {
    static func run(into dir: String) -> Never {
        let model = AppModel()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func save(_ view: NSView?, _ name: String) {
            guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
        func window(_ size: NSSize, _ appearance: NSAppearance.Name) -> NSWindow {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: appearance)
            return w
        }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let mode = appearance == .aqua ? "light" : "dark"
            for section in SettingsSection.allCases {
                let w = window(NSSize(width: 900, height: 640), appearance)
                w.contentView = NSHostingView(rootView: SettingsView(model: model, section: section))
                w.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.4))
                save(w.contentView?.superview ?? w.contentView, "\(section.rawValue)-\(mode)")
            }
            let w = window(NSSize(width: 580, height: 480), appearance)
            let host = NSHostingView(rootView: WelcomeView(model: model) {})
            w.contentView = host
            w.setContentSize(host.fittingSize)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            save(w.contentView, "welcome-\(mode)")
        }
        for (name, style, size) in [("banner-full", WarningStyle.full, NSSize(width: 720, height: 170)),
                                    ("banner-gentle", WarningStyle.gentle, NSSize(width: 720, height: 170)),
                                    ("banner-medium", WarningStyle.gentle, NSSize(width: 440, height: 110))] {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.backgroundColor = .white
            window.contentView = NSHostingView(rootView: BannerView(
                title: style.displayText, reasons: "Screen shared by zoom.us · Mic on: Microsoft Teams",
                apps: "Safari, Arc", lit: [.screen, .mic], big: size.height > 110, flash: false, color: style.color.swiftUI,
                close: {}, dismiss: {}))
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            save(window.contentView, name)
        }
        exit(0)
    }
}
