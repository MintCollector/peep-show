import Foundation

/// A rule that marks a window as private, matched case-insensitively against one
/// Accessibility attribute of the window.
public struct WindowMarker: Codable, Equatable, Hashable, Sendable {
    public enum Field: String, Codable, Sendable { case title, identifier }
    public enum Match: String, Codable, Sendable { case suffix, contains }

    public var field: Field
    public var match: Match
    public var text: String

    public init(field: Field, match: Match, text: String) {
        self.field = field
        self.match = match
        self.text = text
    }

    func matches(title: String?, identifier: String?) -> Bool {
        guard let value = (field == .title ? title : identifier)?.lowercased(), !text.isEmpty else { return false }
        let t = text.lowercased()
        return match == .suffix ? value.hasSuffix(t) : value.contains(t)
    }
}

public enum PrivateWindowMatcher {
    /// Title markers match only at the end, so a normal tab titled "Incognito mode explained"
    /// doesn't count.
    public static let defaultMarkers: [WindowMarker] = [
        // Tested on macOS 27: Safari's AXTitle ends ", Private Browsing".
        WindowMarker(field: .title, match: .suffix, text: ", Private Browsing"),
        // Tested on macOS 27: Arc's AXIdentifier is "bigIncognitoBrowserWindow-…".
        WindowMarker(field: .identifier, match: .contains, text: "Incognito"),
        // Not tested yet (browsers not installed): Chrome / Brave, Firefox, Edge, Brave.
        WindowMarker(field: .title, match: .suffix, text: " - Incognito"),
        WindowMarker(field: .title, match: .suffix, text: "Private Browsing"),
        WindowMarker(field: .title, match: .suffix, text: "InPrivate"),
        WindowMarker(field: .title, match: .suffix, text: " - Private"),
    ]

    public static func isPrivate(title: String?, identifier: String?, markers: [WindowMarker]) -> Bool {
        markers.contains { $0.matches(title: title, identifier: identifier) }
    }
}

/// A private window found on screen.
public struct PrivateWindow: Equatable, Hashable, Sendable {
    public let bundleID: String
    public let appName: String
    /// The window's AXIdentifier, or "<pid>-<index>" when it has none.
    public let windowKey: String
    public let displayID: UInt32?

    public init(bundleID: String, appName: String, windowKey: String, displayID: UInt32?) {
        self.bundleID = bundleID
        self.appName = appName
        self.windowKey = windowKey
        self.displayID = displayID
    }
}

public enum BrowserList {
    public static let defaultBundleIDs: [String] = [
        "com.apple.Safari",
        "company.thebrowser.Browser", // Arc
        "com.google.Chrome",
        "org.mozilla.firefox",
        "com.brave.Browser",
        "com.microsoft.edgemac",
        "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
        "com.kagi.kagimacOS", // Orion
        "app.zen-browser.zen",
    ]
}
