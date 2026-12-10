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
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for section in SettingsSection.allCases {
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 640),
                                      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
                window.titlebarAppearsTransparent = true
                window.appearance = NSAppearance(named: appearance)
                window.contentView = NSHostingView(rootView: SettingsView(model: model, section: section))
                window.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.4))
                guard let view = window.contentView?.superview ?? window.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let name = "\(section.rawValue)-\(appearance == .aqua ? "light" : "dark").png"
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 480),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: appearance)
            let host = NSHostingView(rootView: WelcomeView(model: model) {})
            window.contentView = host
            window.setContentSize(host.fittingSize)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = "welcome-\(appearance == .aqua ? "light" : "dark").png"
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        for (name, style) in [("banner-full", WarningStyle.full), ("banner-gentle", WarningStyle.gentle)] {
            let size = NSSize(width: 720, height: 170)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.backgroundColor = .white
            window.contentView = NSHostingView(rootView: BannerView(
                title: style.displayText, reasons: "Screen shared by zoom.us · Mic on: Microsoft Teams",
                apps: "Safari, Arc", big: true, flash: false, color: style.color.swiftUI, dismiss: {}))
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
        exit(0)
    }
}
