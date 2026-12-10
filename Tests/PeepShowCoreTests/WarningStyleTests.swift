import Foundation
import Testing
@testable import PeepShowCore

// James: levels told apart by colour, not position; each level's look is a setting.
@Test func levelsDifferByColourNotPositionByDefault() {
    let s = Settings.defaults
    let gentle = s.style(for: .gentle), full = s.style(for: .full)
    #expect(gentle.color == .orange && full.color == .red)
    #expect(gentle.position == full.position && gentle.position == .top)
    #expect(gentle.size == full.size && full.size == .large)
    #expect(!gentle.alert && full.alert && !gentle.flash && !full.flash)
}

@Test func eachLevelKeepsItsOwnStyle() {
    var s = Settings.defaults
    s.styles[.gentle] = WarningStyle(color: .yellow, size: .medium, position: .topRight, flash: true, alert: true)
    #expect(s.style(for: .gentle).position == .topRight && s.style(for: .gentle).color == .yellow)
    #expect(s.style(for: .full).color == .red)
}

@Test func alertFollowsTheLevelsStyle() {
    var s = Settings.defaults
    s.styles[.gentle] = WarningStyle(color: .orange, size: .large, position: .top, flash: false, alert: true)
    let snapMic = snap([teamsMic], [safariPrivate])
    #expect(AlertOutputChooser.choose(level: .gentle, settings: s, route: .headphones, snapshot: snapMic) == .sound)
    s.styles[.full] = WarningStyle(color: .red, size: .large, position: .top, flash: false, alert: false)
    #expect(AlertOutputChooser.choose(level: .full, settings: s, route: .headphones, snapshot: snapMic) == .none)
}

@Test func settingsWithoutStylesDecodeToDefaults() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"soundName":"Ping"}"#.utf8))
    #expect(s.styles == Settings.defaults.styles && s.soundName == "Ping")
}

@Test func stylesSurviveTheStore() {
    let d = UserDefaults(suiteName: "peepshow-style-\(UUID())")!
    let store = SettingsStore(defaults: d)
    var s = Settings.defaults
    s.styles[.full] = WarningStyle(color: .purple, size: .fullWidth, position: .center, flash: true, alert: true)
    store.settings = s
    #expect(store.settings.style(for: .full).position == .center)
}

// James: the banner's text is a setting too, per level.
@Test func eachLevelHasItsOwnBannerText() {
    var s = Settings.defaults
    #expect(s.style(for: .full).text == "Private window open")
    #expect(s.style(for: .gentle).text == "Private window open")
    s.styles[.gentle]?.text = "Heads up: private tab"
    #expect(s.style(for: .gentle).text == "Heads up: private tab" && s.style(for: .full).text == "Private window open")
}

@Test func blankTextShowsTheDefault() {
    var style = WarningStyle.full
    style.text = "   "
    #expect(style.displayText == "Private window open")
}

@Test func stylesSavedBeforeTextExistedStillLoad() throws {
    let old = #"{"color":"yellow","size":"medium","position":"center","flash":true,"alert":false}"#
    let style = try JSONDecoder().decode(WarningStyle.self, from: Data(old.utf8))
    #expect(style.color == .yellow && style.position == .center && style.text == "Private window open")
}

// James: optionally get rid of the private window when the critical (full) warning fires.
@Test func noActionByDefault() {
    #expect(Settings.defaults.style(for: .full).action == .none && Settings.defaults.style(for: .gentle).action == .none)
}

private func fullWith(_ action: PrivateWindowAction) -> Settings {
    var s = Settings.defaults
    s.styles[.full]?.action = action
    return s
}

private let fullDecision = Decision(level: .full, reasons: [zoomShare], privateWindows: [safariPrivate, arcPrivate])

@Test func actionTargetsTheNewPrivateWindows() {
    let plan = PrivateWindowActions.plan(decision: fullDecision, previous: .quiet, settings: fullWith(.quitApp))
    #expect(plan?.action == .quitApp && plan?.windows == [safariPrivate, arcPrivate])
}

@Test func actionRunsOncePerWindow() {
    let earlier = Decision(level: .full, reasons: [zoomShare], privateWindows: [safariPrivate])
    let plan = PrivateWindowActions.plan(decision: fullDecision, previous: earlier, settings: fullWith(.closeWindows))
    #expect(plan?.windows == [arcPrivate])
    #expect(PrivateWindowActions.plan(decision: fullDecision, previous: fullDecision, settings: fullWith(.closeWindows)) == nil)
}

@Test func actionSkipsOtherLevelsAndTheTestWarning() {
    let gentle = Decision(level: .gentle, reasons: [teamsMic], privateWindows: [safariPrivate])
    #expect(PrivateWindowActions.plan(decision: gentle, previous: .quiet, settings: fullWith(.quitApp)) == nil)
    let test = Decision(level: .full, reasons: [zoomShare],
                        privateWindows: [PrivateWindow(bundleID: "test", appName: "Test", windowKey: "test", displayID: nil)])
    #expect(PrivateWindowActions.plan(decision: test, previous: .quiet, settings: fullWith(.quitApp)) == nil)
}

@Test func stylesSavedBeforeActionsExistedHaveNoAction() throws {
    let old = #"{"color":"red","size":"large","position":"top","flash":false,"alert":true,"text":"Hi"}"#
    #expect(try JSONDecoder().decode(WarningStyle.self, from: Data(old.utf8)).action == .none)
}
