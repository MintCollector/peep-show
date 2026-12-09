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
