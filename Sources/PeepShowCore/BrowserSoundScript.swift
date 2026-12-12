import Foundation

/// AppleScript that silences only a browser's private windows, so a call in one of its normal
/// windows keeps its sound. macOS can only mute a whole app, and a browser plays every window's
/// sound from one process.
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

    public static func supports(_ bundleID: String) -> Bool { privateTests[bundleID] != nil }

    /// Runs its first argument as JavaScript in every tab of every private window, and prints how
    /// many tabs took it. Nil for a browser that can't be scripted this way.
    public static func script(for bundleID: String) -> String? {
        guard let isPrivate = privateTests[bundleID] else { return nil }
        return """
        on run argv
            set n to 0
            with timeout of 3 seconds
                tell application id "\(bundleID)"
                    repeat with w in windows
                        if \(isPrivate) then
                            repeat with t in tabs of w
                                try
                                    execute t javascript (item 1 of argv)
                                    set n to n + 1
                                end try
                            end repeat
                        end if
                    end repeat
                end tell
            end timeout
            return n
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
