import Testing
@testable import PeepShowCore

private func isPrivate(_ title: String?, _ identifier: String?) -> Bool {
    PrivateWindowMatcher.isPrivate(title: title, identifier: identifier, markers: PrivateWindowMatcher.defaultMarkers)
}

@Test func safariPrivateWindowByTitle() {
    #expect(isPrivate("Start Page, Private Browsing", "SafariWindow?IsSecure=false&UUID=ABB70DDA"))
}

@Test func safariNormalWindow() {
    #expect(!isPrivate("Start Page", "SafariWindow?IsSecure=false&UUID=09E82B3E"))
}

@Test func arcIncognitoWindowByIdentifier() {
    #expect(isPrivate("Space 1", "bigIncognitoBrowserWindow-58F9D7A5"))
    #expect(!isPrivate("Memer", "bigBrowserWindow-B690E887"))
}

@Test func pageTitleMentioningIncognitoIsNotPrivate() {
    #expect(!isPrivate("Incognito mode explained - Google Search", nil))
}

@Test func titleMarkersIgnoreCase() {
    #expect(isPrivate("private browsing tips, private browsing", nil))
}

@Test func noTitleOrIdentifierIsNotPrivate() {
    #expect(!isPrivate(nil, nil))
}

@Test func browserListHasSafariAndArc() {
    #expect(BrowserList.defaultBundleIDs.contains("com.apple.Safari"))
    #expect(BrowserList.defaultBundleIDs.contains("company.thebrowser.Browser"))
}

private struct Node: ChromeNode {
    var role: String?
    var title: String?
    var children: [Node] = []
}

private func group(_ title: String?, _ children: [Node] = []) -> Node { Node(role: "AXGroup", title: title, children: children) }
private func button(_ title: String?, _ children: [Node] = []) -> Node { Node(role: "AXButton", title: title, children: children) }

/// Ardia's trees as read on macOS 27 (Ardia 0.2.51), trimmed.
private let ardiaPrivateNewTab = Node(role: "AXWindow", title: "Ardia", children: [
    group(nil, [button("Go Back (⌘[)"), group("Incognito"), Node(role: "Heading", title: "Incognito")]),
    button(nil),
])
private let ardiaPrivatePage = Node(role: "AXWindow", title: "Ardia", children: [
    Node(role: "AXScrollArea", children: [Node(role: "AXWebArea", title: "Google")]),
    group(nil, [button("Refresh (⌘R)"), button("Edit Address", [group("Incognito"), button("Site Controls")])]),
])
private let ardiaNormal = Node(role: "AXWindow", title: "Ardia", children: [
    Node(role: "AXScrollArea", children: [Node(role: "AXWebArea", title: "Incognito", children: [group("Incognito")])]),
    group(nil, [button("Incognito"), button("Edit Address", [button("Site Controls")])]),
])

@Test func ardiaPrivateWindowByToolbarBadge() {
    #expect(PrivateWindowMatcher.hasToolbarBadge(ardiaPrivateNewTab, badge: "Incognito"))
    #expect(PrivateWindowMatcher.hasToolbarBadge(ardiaPrivatePage, badge: "Incognito"))
}

@Test func ardiaNormalWindowIgnoresPageContentAndTabs() {
    #expect(!PrivateWindowMatcher.hasToolbarBadge(ardiaNormal, badge: "Incognito"))
}

@Test func toolbarBadgeStopsAtDepth() {
    let deep = Node(role: "AXWindow", children: [group(nil, [group(nil, [group(nil, [group("Incognito")])])])])
    #expect(!PrivateWindowMatcher.hasToolbarBadge(deep, badge: "Incognito"))
}

@Test func ardiaIsWatchedAndHasABadge() {
    #expect(BrowserList.defaultBundleIDs.contains("com.ardia.browser"))
    #expect(PrivateWindowMatcher.toolbarBadges["com.ardia.browser"] == "Incognito")
}

// Real titles from Chrome 158 and Helium. The saved markers don't know this ending.
@Test func chromiumPrivateWindowsAreFoundWithOldSavedMarkers() {
    func isPrivate(_ title: String, _ app: String) -> Bool {
        PrivateWindowMatcher.isPrivate(title: title, identifier: nil, bundleID: app, markers: PrivateWindowMatcher.defaultMarkers)
    }
    #expect(isPrivate("Peep tone - Audio playing - Google Chrome (Incognito)", "com.google.Chrome"))
    #expect(isPrivate("Peep tone - Audio playing - Helium (Incognito)", "net.imput.helium"))
    #expect(!isPrivate("What is (Incognito) - Google Chrome", "com.google.Chrome"))
    #expect(!isPrivate("Browsing privately (Incognito)", "com.apple.Safari"))
    #expect(!isPrivate("Browsing privately (Incognito)", "org.mozilla.firefox"))
}
