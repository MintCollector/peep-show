import AppKit
import PeepShowCore

/// Silences a browser's private windows through AppleScript, off the main thread. Needs the
/// person's Automation permission for that browser; without it, does nothing.
public final class BrowserSound: @unchecked Sendable {
    /// Serial, so a mute and an unmute land in the order they were asked for.
    private let queue = DispatchQueue(label: "peepshow.sound", qos: .userInteractive)
    private let permissionQueue = DispatchQueue(label: "peepshow.sound.permission")
    private var asked: Set<String> = []

    public init() {}

    public func mute(_ bundleIDs: Set<String>) { run(BrowserSoundScript.mute, in: bundleIDs) }
    public func unmute(_ bundleIDs: Set<String>) { run(BrowserSoundScript.unmute, in: bundleIDs) }

    /// Asks for the Automation permission, once per browser per launch; macOS itself only shows
    /// the prompt until it's answered. Call from the main thread, and never while the screen may
    /// be seen.
    public func askPermission(for bundleIDs: Set<String>) {
        for id in bundleIDs where BrowserSoundScript.supports(id) && asked.insert(id).inserted {
            // Blocks until the prompt is answered.
            permissionQueue.async { _ = Self.allowed(id, ask: true) }
        }
    }

    private func run(_ javascript: String, in bundleIDs: Set<String>) {
        for id in bundleIDs {
            guard let script = BrowserSoundScript.script(for: id) else { continue }
            queue.async {
                // Never prompt here: a share may be live.
                guard Self.allowed(id, ask: false) else { return }
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                p.arguments = ["-e", script, javascript]
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                guard (try? p.run()) != nil else { return }
                p.waitUntilExit()
            }
        }
    }

    private static func allowed(_ bundleID: String, ask: Bool) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let desc = target.aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, ask) == noErr
    }
}
