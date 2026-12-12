import Foundation

/// AppleScript that silences only a browser's private windows, so a call in one of its normal
/// windows keeps its sound. macOS itself can only mute a whole app.
public enum BrowserSoundScript {
    /// How a browser is scripted, read from its own scripting dictionary, so any browser that
    /// allows it works without being known by name.
    public enum Dialect: Sendable, Equatable {
        /// Windows have an `incognito` flag.
        case incognitoFlag
        /// Chromium's own: windows have a `mode` of "normal" or "incognito".
        case mode
        /// `do JavaScript`. Can't say which windows are private, so it's given their IDs, which
        /// are the window server's.
        case windowIDs

        /// Nil for a browser that can't run JavaScript in a tab or single out private windows.
        public init?(dictionary: String) {
            func names(_ name: String) -> Bool { dictionary.contains("name=\"\(name)\"") }
            if names("do JavaScript") {
                self = .windowIDs
            } else if names("execute"), names("javascript"), names("incognito") {
                self = .incognitoFlag
            } else if names("execute"), names("javascript"), names("mode"), dictionary.contains("incognito") {
                self = .mode
            } else {
                return nil
            }
        }
    }

    /// What running JavaScript in the private tabs came to. Printed by the scripts below.
    public enum Outcome: String, Sendable {
        /// Every loaded page in a private tab took it.
        case done
        /// The browser's "Allow JavaScript from Apple Events" is off.
        case javaScriptOff = "off"
        /// No page to run it in.
        case noPage = "none"
        case failed

        public init(output: String?) {
            self = output.flatMap { Outcome(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? .failed
        }
    }

    /// Runs its first argument as JavaScript in every page of every private window. The other
    /// arguments are those windows' IDs, which only `.windowIDs` uses.
    public static func script(for bundleID: String, _ dialect: Dialect) -> String { build(bundleID, dialect, probe: false) }

    /// The same, in just one page of any window: whether the browser lets JavaScript in at all.
    public static func probe(for bundleID: String, _ dialect: Dialect) -> String { build(bundleID, dialect, probe: true) }

    /// Windows are held by ID, never by position: hiding a window reorders them, and a position
    /// would then point at someone's normal window.
    private static func build(_ bundleID: String, _ dialect: Dialect, probe: Bool) -> String {
        let windows = dialect == .windowIDs && !probe ? "rest of argv" : "(get id of every window)"
        let windowID = dialect == .windowIDs ? "((contents of windowID) as integer)" : "(contents of windowID)"
        let isPrivate = switch dialect {
        case _ where probe: "true"
        case .incognitoFlag: "incognito of w is true"
        case .mode: "mode of w is \"incognito\""
        case .windowIDs: "true"
        }
        // Safari's tabs have no IDs; their window does.
        let tabs = dialect == .windowIDs ? "tabs of w" : "(get id of every tab of w)"
        let tab = dialect == .windowIDs ? "(contents of tabRef)" : "tab id (contents of tabRef) of w"
        let execute = dialect == .windowIDs ? "do JavaScript (item 1 of argv) in t" : "execute t javascript (item 1 of argv)"
        return """
        on run argv
            set outcome to "none"
            with timeout of 3 seconds
                tell application id "\(bundleID)"
                    repeat with windowID in \(windows)
                        try
                            set w to window id \(windowID)
                            if \(isPrivate) then
                                repeat with tabRef in \(tabs)
                                    set t to \(tab)
                                    set address to URL of t
                                    if address is not missing value and address starts with "http" then
                                        try
                                            \(execute)
                                            if outcome is "none" then set outcome to "done"
                                            \(probe ? "return outcome" : "")
                                        on error message number n
                                            if n is 12 or message contains "Allow JavaScript" then return "off"
                                            -- -10000: the tab is asleep, so it's silent.
                                            if n is not -10000 then set outcome to "failed"
                                        end try
                                    end if
                                end repeat
                            end if
                        on error number n
                            -- -1728: the window has closed since.
                            if n is not -1728 then set outcome to "failed"
                        end try
                    end repeat
                end tell
            end timeout
            return outcome
        end run
        """
    }

    /// Pauses and mutes everything playing, stops anything that starts later, and closes
    /// picture-in-picture, which would float on after its window is hidden. Reads nothing back.
    /// Frames from another site are out of reach.
    public static let mute = """
    (() => {
      if (window.__hush) { window.__hush.run(); return 0; }
      const h = { muted: new Set(), roots: new Set() };
      h.stop = e => {
        if (!e || typeof e.pause !== 'function') return;
        if (!e.muted) { e.muted = true; h.muted.add(e); }
        e.pause();
      };
      h.onPlay = ev => h.stop(ev.target);
      h.walk = root => {
        if (!h.roots.has(root)) { h.roots.add(root); root.addEventListener('play', h.onPlay, true); }
        for (const e of root.querySelectorAll('*')) {
          if (e.localName === 'video' || e.localName === 'audio') h.stop(e);
          if (e.shadowRoot) h.walk(e.shadowRoot);
          if (e.localName === 'iframe') { try { if (e.contentDocument) h.walk(e.contentDocument); } catch (_) {} }
        }
      };
      h.run = () => {
        if (document.pictureInPictureElement) document.exitPictureInPicture().catch(() => {});
        h.walk(document);
      };
      window.__hush = h;
      h.run();
      return 0;
    })()
    """

    /// Undoes `mute`: what it muted can be heard again, but stays paused.
    public static let unmute = """
    (() => {
      const h = window.__hush;
      if (!h) return 0;
      for (const r of h.roots) r.removeEventListener('play', h.onPlay, true);
      for (const e of h.muted) e.muted = false;
      delete window.__hush;
      return 0;
    })()
    """
}
