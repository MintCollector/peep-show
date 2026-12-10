import Foundation
import Testing
@testable import PeepShowCore

@Test func panicShortcutDefaultsToControlOptionCommandP() {
    #expect(Settings.defaults.panicShortcut.display == "⌃⌥⌘P")
}

@Test func shortcutShowsModifiersInAppleOrder() {
    let s = Shortcut(keyCode: 0x60, modifiers: [.command, .shift, .option, .control], key: "F5")
    #expect(s.display == "⌃⌥⇧⌘F5")
}

@Test func shortcutNeedsMoreThanShift() {
    #expect(!Shortcut(keyCode: 0x23, modifiers: [], key: "P").isUsable)
    #expect(!Shortcut(keyCode: 0x23, modifiers: [.shift], key: "P").isUsable)
    #expect(Shortcut(keyCode: 0x23, modifiers: [.shift, .command], key: "P").isUsable)
}

@Test func settingsSavedBeforeTheRecorderKeepTheDefault() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"panicHotkey":false}"#.utf8))
    #expect(!s.panicHotkey && s.panicShortcut == .panicDefault)
}

@Test func shortcutSurvivesTheStore() throws {
    var s = Settings.defaults
    s.panicShortcut = Shortcut(keyCode: 0x31, modifiers: [.option, .command], key: "Space")
    let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
    #expect(back.panicShortcut == s.panicShortcut)
}
