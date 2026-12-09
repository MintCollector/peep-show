import Foundation
import Testing
@testable import PeepShowCore

private func freshDefaults() -> UserDefaults {
    let name = "peepshow-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
}

@Test func defaultsMatchTheSpec() {
    let s = Settings.defaults
    #expect(Sensor.allCases.allSatisfy { s.enabled[$0] == true })
    #expect(s.levels[.screen] == .full && s.levels[.vnc] == .full)
    #expect(s.levels[.camera] == .gentle && s.levels[.mic] == .gentle)
    #expect(s.watchedApps == BrowserList.defaultBundleIDs)
    #expect(!s.scanAllApps && s.soundEnabled && s.hapticEnabled && !s.flash && s.startAtLogin)
    #expect(s.soundName == "Sosumi" && s.bannerSize == .large && s.pausedUntil == nil)
}

@Test func settingsRoundTripThroughStore() {
    let d = freshDefaults()
    var s = Settings.defaults
    s.soundName = "Glass"
    s.ignoredApps = ["com.apple.VoiceMemos"]
    SettingsStore(defaults: d).settings = s
    #expect(SettingsStore(defaults: d).settings == s)
}

@Test func emptyStoreGivesDefaults() {
    #expect(SettingsStore(defaults: freshDefaults()).settings == Settings.defaults)
}

@Test func missingKeysFallBackToDefaults() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"soundEnabled":false}"#.utf8))
    var expected = Settings.defaults
    expected.soundEnabled = false
    #expect(s == expected)
}
