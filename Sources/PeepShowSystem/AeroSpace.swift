import AppKit

/// AeroSpace, a tiling window manager, would put a window that Peep Show moved straight back. So
/// when it's running, it's asked to do the hiding: a window on a workspace that isn't shown.
enum AeroSpace {
    /// A neutral name: some menu bars list the workspaces.
    static let awayWorkspace = "away"

    /// Its command-line tool, or nil when AeroSpace isn't running.
    static var tool: URL? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "bobko.aerospace").isEmpty else { return nil }
        return ["/opt/homebrew/bin/aerospace", "/usr/local/bin/aerospace"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }

    /// The workspace a window is on, or nil when AeroSpace doesn't manage it.
    static func workspace(of window: CGWindowID, tool: URL) -> String? {
        let list = run(tool, ["list-windows", "--all", "--format", "%{window-id}|%{workspace}"]) ?? ""
        let prefix = "\(window)|"
        for line in list.split(separator: "\n") where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count))
        }
        return nil
    }

    static func move(_ window: CGWindowID, to workspace: String, tool: URL) -> Bool {
        run(tool, ["move-node-to-workspace", "--window-id", "\(window)", "--", workspace]) != nil
    }

    /// The output, or nil when it failed or took over a second.
    private static func run(_ tool: URL, _ arguments: [String]) -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = tool
        p.arguments = arguments
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let stop = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1, execute: stop)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        stop.cancel()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}

/// The window's ID in the window server. Accessibility has no public way to get it.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

func windowID(of element: AXUIElement) -> CGWindowID? {
    var id: CGWindowID = 0
    return _AXUIElementGetWindow(element, &id) == .success && id != 0 ? id : nil
}
