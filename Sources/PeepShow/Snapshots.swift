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
        // With whatever this Mac hasn't allowed.
        model.checkMissing()
        let missing = window(NSSize(width: 900, height: 640), .aqua)
        missing.contentView = NSHostingView(rootView: SettingsView(model: model))
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        save(missing.contentView?.superview, "missing")
        // Below the fold in the Warning pane.
        let muting = NSHostingView(rootView: MutingCard().padding(24).frame(width: 640).background(Color(nsColor: .windowBackgroundColor)))
        let mutingWindow = NSWindow(contentRect: NSRect(origin: .zero, size: muting.fittingSize), styleMask: [.borderless],
                                    backing: .buffered, defer: false)
        mutingWindow.appearance = NSAppearance(named: .aqua)
        mutingWindow.contentView = muting
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        mutingWindow.setContentSize(muting.fittingSize)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        save(muting, "muting")
        for (name, style, size) in [("banner-full", WarningStyle.full, NSSize(width: 720, height: 170)),
                                    ("banner-gentle", WarningStyle.gentle, NSSize(width: 720, height: 170)),
                                    ("banner-medium", WarningStyle.gentle, NSSize(width: 440, height: 110))] {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.backgroundColor = .white
            window.contentView = NSHostingView(rootView: BannerView(
                title: style.displayText, reasons: "Screen shared by zoom.us · Mic on: Microsoft Teams",
                apps: "Safari, Arc", lit: [.screen, .mic], big: size.height > 110, flash: false, color: style.color.swiftUI,
                close: {}, hide: {}, dismiss: { _ in }))
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            save(window.contentView, name)
        }
        // Every look after Dismiss is clicked, and Bold at its small size.
        for (name, look, big) in [("card", BannerLook.card, true), ("capsule", .capsule, true), ("alert", .alert, true),
                                  ("bold", .bold, true), ("medium", .bold, false)] {
            let banner = BannerView(look: look, title: WarningStyle.defaultText, reasons: "Screen shared by zoom.us · Mic on: Microsoft Teams",
                                    apps: "Safari, Arc", lit: [.screen, .mic], big: big, flash: false, color: BannerColor.red.swiftUI,
                                    close: {}, hide: {}, dismiss: { _ in }, choosingDismiss: true)
            let host = NSHostingView(rootView: banner.frame(width: look == .bold ? (big ? 720 : 440) : nil, height: look == .bold ? (big ? 170 : 110) : nil))
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless],
                             backing: .buffered, defer: false)
            w.contentView = host
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            save(host, "dismiss-\(name)")
        }
        // Each Apple-style look over a desktop, light and dark: their glass shows what's behind.
        Glass.withinWindow = true
        for look in [BannerLook.card, .capsule, .alert] {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                for (level, style) in [("full", WarningStyle.full), ("gentle", WarningStyle.gentle)] {
                    let banner = BannerView(look: look, title: style.displayText,
                                            reasons: "Screen shared by zoom.us · Mic on: Microsoft Teams", apps: "Safari, Arc",
                                            lit: [.screen, .mic], big: true, flash: false, color: style.color.swiftUI,
                                            close: {}, hide: {}, dismiss: { _ in })
                    let host = NSHostingView(rootView: banner.padding(28).background(SnapshotDesktop()))
                    let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless],
                                     backing: .buffered, defer: false)
                    w.appearance = NSAppearance(named: appearance)
                    w.contentView = host
                    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                    save(host, "banner-\(look.rawValue)-\(level)-\(appearance == .aqua ? "light" : "dark")")
                }
            }
        }
        exit(0)
    }
}

/// A stand-in desktop behind the snapshot banners.
private struct SnapshotDesktop: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.16, green: 0.35, blue: 0.62), Color(red: 0.45, green: 0.32, blue: 0.62),
                                Color(red: 0.85, green: 0.52, blue: 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
