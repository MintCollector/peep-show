import Foundation

/// A rule that marks a window as private, matched case-insensitively against one
/// Accessibility attribute of the window.
public struct WindowMarker: Codable, Equatable, Hashable, Sendable {
    public enum Field: String, Codable, Sendable { case title, identifier }
    public enum Match: String, Codable, Sendable { case suffix, contains }

    public var field: Field
    public var match: Match
    public var text: String
    /// Apps this marker doesn't apply to: browsers whose own private marker is known, where a
    /// generic ending would only ever match a page title.
    public var skipApps: [String]

    public init(field: Field, match: Match, text: String, skipApps: [String] = []) {
        self.field = field
        self.match = match
        self.text = text
        self.skipApps = skipApps
    }

    func matches(title: String?, identifier: String?, bundleID: String?) -> Bool {
        if let bundleID, skipApps.contains(bundleID) { return false }
        guard let value = (field == .title ? title : identifier)?.lowercased(), !text.isEmpty else { return false }
        let t = text.lowercased()
        return match == .suffix ? value.hasSuffix(t) : value.contains(t)
    }
}

extension WindowMarker {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(field: try c.decode(Field.self, forKey: .field),
                  match: try c.decode(Match.self, forKey: .match),
                  text: try c.decode(String.self, forKey: .text),
                  skipApps: c.decode(.skipApps, or: []))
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
        // Not tested yet (browsers not installed): Chrome / Brave, Firefox, Edge, Brave. Skipped
        // for Safari and Arc, whose normal windows carry the bare page title.
        WindowMarker(field: .title, match: .suffix, text: " - Incognito", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: "Private Browsing", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: "InPrivate", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: " - Private", skipApps: knownMarkerApps),
    ]

    /// Chromium's endings. Always checked, on top of the saved markers: those were saved before
    /// these existed. Skipped for browsers whose windows carry the bare page title.
    static let chromiumMarkers: [WindowMarker] = [
        // Tested on macOS 27, Chrome 158 and Helium: "Page - Google Chrome (Incognito)".
        "(Incognito)",
        // Not tested: Brave and Edge, from Chromium's same pattern.
        "(Private)", "(InPrivate)",
    ].map { WindowMarker(field: .title, match: .suffix, text: $0, skipApps: knownMarkerApps + ["org.mozilla.firefox", "app.zen-browser.zen"]) }

    static let knownMarkerApps = ["com.apple.Safari", "company.thebrowser.Browser"]

    public static func isPrivate(title: String?, identifier: String?, bundleID: String? = nil,
                                 markers: [WindowMarker]) -> Bool {
        (markers + chromiumMarkers).contains { $0.matches(title: title, identifier: identifier, bundleID: bundleID) }
    }

    /// Browsers whose private windows look like normal ones from the outside (same title, no ID),
    /// with the title of the group their toolbar shows only in a private window. Built in rather
    /// than a marker, so it reaches settings saved before it existed.
    /// Tested on macOS 27, Ardia 0.2.51: every window's AXTitle is "Ardia" and AXIdentifier is
    /// empty. A private window's toolbar holds an AXGroup titled "Incognito": on a new tab it sits
    /// right in the toolbar, with a page loaded it's inside the "Edit Address" button.
    public static let toolbarBadges: [String: String] = ["com.ardia.browser": "Incognito"]

    /// How far below the window to look for a toolbar badge.
    public static let badgeDepth = 3

    /// Whether this window's chrome holds a group titled `badge`, within `badgeDepth` levels.
    /// Never looks inside web content, so a page that says "Incognito" can't count.
    public static func hasToolbarBadge<Node: ChromeNode>(_ window: Node, badge: String) -> Bool {
        func search(_ node: Node, _ depth: Int) -> Bool {
            guard depth < badgeDepth else { return false }
            return node.children.contains { child in
                if child.role == "AXGroup", child.title?.caseInsensitiveCompare(badge) == .orderedSame { return true }
                if child.role == "AXScrollArea" || child.role == "AXWebArea" { return false }
                return search(child, depth + 1)
            }
        }
        return search(window, 0)
    }
}

/// One element of a window's Accessibility tree, as far as `hasToolbarBadge` needs it.
public protocol ChromeNode {
    var role: String? { get }
    var title: String? { get }
    var children: [Self] { get }
}

/// A private window found on screen.
public struct PrivateWindow: Equatable, Hashable, Sendable {
    public let bundleID: String
    public let appName: String
    /// The window's AXIdentifier, or one made from its Accessibility element when it has none.
    /// Stable for the window's life.
    public let windowKey: String
    public let displayID: UInt32?

    public init(bundleID: String, appName: String, windowKey: String, displayID: UInt32?) {
        self.bundleID = bundleID
        self.appName = appName
        self.windowKey = windowKey
        self.displayID = displayID
    }

    /// Which window this is, wherever it sits.
    public var identity: String { "\(bundleID)|\(windowKey)" }
}

public enum BrowserList {
    public static let defaultBundleIDs: [String] = [
        "com.apple.Safari",
        "company.thebrowser.Browser", // Arc
        "com.ardia.browser",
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
