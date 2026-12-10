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
    #expect(s.levels[.camera] == .full && s.levels[.mic] == .gentle)
    #expect(s.watchedApps == BrowserList.defaultBundleIDs)
    #expect(s.scanAllApps && s.soundEnabled && s.hapticEnabled && s.startAtLogin)
    #expect(s.soundName == "Sosumi" && s.pausedUntil == nil)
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

@Test func missingSensorsCountAtFullAlarm() {
    var s = Settings.defaults
    s.enabled = [:]
    s.levels = [:]
    #expect(s.isEnabled(.camera) && s.level(for: .camera) == .full)
}

@Test func vncLeakyStaysOutOfTheAppList() {
    var s = Settings.defaults
    s.leakyAppIDs = ["us.zoom.xos"]
    s.vncLeaky = true
    #expect(s.leakyApps == ["us.zoom.xos", "vnc"])
    s.leakyAppIDs = ["com.example.app"]
    #expect(s.leakyAppIDs == ["com.example.app"] && s.vncLeaky)
    s.vncLeaky = false
    #expect(s.leakyApps == ["com.example.app"])
}

@Test func pausePresets() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    #expect(PausePreset.fifteenMinutes.until(from: now, calendar: cal) == now.addingTimeInterval(900))
    #expect(PausePreset.oneHour.until(from: now, calendar: cal) == now.addingTimeInterval(3600))
    let tomorrow = PausePreset.untilTomorrow.until(from: now, calendar: cal)
    #expect(tomorrow > now && tomorrow == cal.startOfDay(for: tomorrow))
    #expect(tomorrow.timeIntervalSince(now) <= 86_400)
}

@Test func degradedDetectionMayBeSeen() {
    var s = snap([], [])
    #expect(!s.mayBeSeen)
    s.screenDetectionDegraded = true
    #expect(s.mayBeSeen)
    #expect(snap([vncLive], []).mayBeSeen)
}
