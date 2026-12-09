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

    enum CodingKeys: String, CodingKey { case field, match, text, skipApps }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        field = try c.decode(Field.self, forKey: .field)
        match = try c.decode(Match.self, forKey: .match)
        text = try c.decode(String.self, forKey: .text)
        skipApps = (try? c.decodeIfPresent([String].self, forKey: .skipApps)) ?? []
    }

    func matches(title: String?, identifier: String?, bundleID: String?) -> Bool {
        if let bundleID, skipApps.contains(bundleID) { return false }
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
        // Not tested yet (browsers not installed): Chrome / Brave, Firefox, Edge, Brave. Skipped
        // for Safari and Arc, whose normal windows carry the bare page title.
        WindowMarker(field: .title, match: .suffix, text: " - Incognito", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: "Private Browsing", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: "InPrivate", skipApps: knownMarkerApps),
        WindowMarker(field: .title, match: .suffix, text: " - Private", skipApps: knownMarkerApps),
    ]

    static let knownMarkerApps = ["com.apple.Safari", "company.thebrowser.Browser"]

    public static func isPrivate(title: String?, identifier: String?, bundleID: String? = nil,
                                 markers: [WindowMarker]) -> Bool {
        markers.contains { $0.matches(title: title, identifier: identifier, bundleID: bundleID) }
    }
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
