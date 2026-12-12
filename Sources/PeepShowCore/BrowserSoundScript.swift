import Foundation

/// AppleScript that silences only a browser's private windows, so a call in one of its normal
/// windows keeps its sound. macOS itself can only mute a whole app.
public enum BrowserSoundScript {
    /// How a browser's AppleScript says a window is private.
    private static let privateTests: [String: String] = {
        let chromium = "mode of w is \"incognito\""
        return [
            "com.ardia.browser": "incognito of w is true",
            "com.google.Chrome": chromium,
            "com.brave.Browser": chromium,
            "com.microsoft.edgemac": chromium,
            "com.vivaldi.Vivaldi": chromium,
        ]
    }()

    /// The browsers that can be scripted this way.
    public static var browsers: [String] { privateTests.keys.sorted() }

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

    /// Runs its first argument as JavaScript in every page of every private window. Nil for a
    /// browser that can't be scripted this way.
    public static func script(for bundleID: String) -> String? {
        privateTests[bundleID].map { build(bundleID, only: $0, firstPageOnly: false) }
    }

    /// The same, in just one page of any window: whether the browser lets JavaScript in at all.
    public static func probe(for bundleID: String) -> String? {
        privateTests[bundleID].map { _ in build(bundleID, only: "true", firstPageOnly: true) }
    }

    /// Windows and tabs are held by ID, never by position: hiding a window reorders them, and a
    /// position would then point at someone's normal window.
    private static func build(_ bundleID: String, only test: String, firstPageOnly: Bool) -> String {
        """
        on run argv
            set outcome to "none"
            with timeout of 3 seconds
                tell application id "\(bundleID)"
                    repeat with windowID in (get id of every window)
                        set w to window id (contents of windowID)
                        if \(test) then
                            repeat with tabID in (get id of every tab of w)
                                set t to tab id (contents of tabID) of w
                                if URL of t starts with "http" then
                                    try
                                        execute t javascript (item 1 of argv)
                                        if outcome is "none" then set outcome to "done"
                                        \(firstPageOnly ? "return outcome" : "")
                                    on error number n
                                        if n is 12 then return "off"
                                        -- -10000: the tab is asleep, so it's silent.
                                        if n is not -10000 then set outcome to "failed"
                                    end try
                                end if
                            end repeat
                        end if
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
