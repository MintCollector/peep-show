<p align="center"><img src="docs/images/icon.png" width="128" alt="Peep Show icon"></p>

<h1 align="center">Peep Show</h1>

<p align="center"><b>A macOS menu bar app that warns you when a private browser window is open while you're on a call or sharing your screen.</b></p>

<p align="center"><img src="docs/images/banner-full.png" width="720" alt="The warning banner"></p>

You're about to share your screen in a meeting, and there's an incognito window sitting behind your slides. Peep Show notices first. When a private window is open **and** your camera, microphone or a screen share is live, it puts a big banner on your screen. Screen shares and recordings can't see that banner. Only you can.

It runs for the person at the keyboard. It isn't a monitoring tool: it stores nothing, reports nothing, and never reads page contents or tab titles.

## What it watches

| Trigger | How Peep Show knows |
|---|---|
| **Camera** | CoreMediaIO tells it when any camera is running, and Control Center's privacy-dot log says which app is using it |
| **Microphone** | CoreAudio reports which processes are recording |
| **Screen sharing** | Control Center's privacy-dot log, plus replayd's capture log (which display, whole screen or windows, with sound or not) |
| **Remote control** | An incoming Apple Screen Sharing connection (port 5900) |
| **Private windows** | Accessibility reads each window's title and identifier: Safari's `…, Private Browsing`, Arc's incognito windows, and title endings used by Chrome, Firefox, Edge and Brave |

Everything is event-driven, so there's no polling loop eating your battery. Two `log stream` processes run all the time and use roughly no CPU.

## Features

- **A banner hidden from capture.** It's drawn with `NSWindow.sharingType = .none` at the highest window level an app can use. Zoom, Meet, QuickTime and screenshots all miss it.
- **Two warning levels.** *Warn* and *Critical* each get their own colour, size, position, text, flash and sound. Each trigger is set to Off, Warn or Critical.
- **Safe wording.** The default text is "Heads up: you're live", so it says nothing awkward even if it somehow got seen.
- **Optional actions.** When a warning fires, Peep Show can hide and mute the private window, close it, or kill the browser outright. The banner has Hide and Close Windows buttons too. Dismiss asks for how long: 5 minutes, or until next time. It can also wait and do this only if you ignore the warning for a set number of seconds.
- **Panic shortcut.** ⌃⌥⌘P closes every private window from any app. Change it in Settings > General.
- **Sound only where it's safe.** It plays a sound only through headphones (never speakers a call's mic could pick up), and never while a share might be carrying your computer's sound. Otherwise it buzzes the trackpad.
- **A neutral menu bar icon.** While you're sharing, the menu bar eyes always look idle, and the menu never says "private".
- **Pause** for 15 minutes, an hour or until tomorrow. Starts at login.

<p align="center">
  <img src="docs/images/triggers-dark.png" width="49%" alt="Triggers">
  <img src="docs/images/warning-dark.png" width="49%" alt="Warning settings">
</p>

## Requirements

- macOS 14 or later (built and tested on macOS 27)
- **Accessibility** permission, so it can read window titles. Peep Show asks on first launch.
- **System Audio Recording** permission, so hiding a window mutes only its browser. Without it, Hide mutes the whole Mac.
- Xcode command line tools (Swift 6) to build

If a permission is missing, the menu bar eyes turn yellow and Settings shows a yellow banner. Everything to allow is in Settings > Permissions.

## Build and install

```sh
make cert      # once per Mac: a local code-signing identity, so permissions survive rebuilds
make install   # build, sign and copy to ~/Applications, then launch
```

Other targets:

```sh
make test          # unit tests (Swift Testing)
make dump          # print what Peep Show sees right now (camera, mic, shares, private windows)
make snapshots     # render every Settings pane, light and dark, to build/snapshots
make test-warning  # show the test banner (LEVEL=warn for the quieter one)
make icon          # redraw the app icon from Sources/PeepShow/Art/IconArt.swift
```

Open Peep Show a second time (from Spotlight or Finder) to bring up Settings. That works even if a menu bar manager hides the icon.

## How it's built

```
Sources/
  PeepShowCore/     pure logic, fully unit-tested: log parsers, window matcher, warning rules, settings
  PeepShowSystem/   macOS monitors: camera, mic, audio route, screen share logs, VNC, Accessibility scanner
  PeepShow/         the app: menu bar, banner, SwiftUI settings, drawn art
  peepshow-dump/    command-line tool that prints live state
```

## Caveats

- **Screen-share detection reads undocumented macOS logs** (Control Center's privacy-dot attributions and replayd's capture filter). A macOS update could change their format. If that happens, Peep Show says detection is degraded and keeps the menu bar icon neutral.
- **The hidden banner depends on each meeting app capturing through ScreenCaptureKit.** If an app can see it, add that app under Warning → "Apps that can see hidden windows". Peep Show will then move the banner to a screen that isn't being shared.

- **Hiding moves the window, it doesn't minimise it.** It goes to a screen corner, where a small piece may show (about 100 by 40 points in Chrome), or to a hidden workspace if you run AeroSpace. Bring it back with Show Hidden Windows in the menu. A full-screen window has to leave full screen first, which macOS animates. If a window won't move, it's minimised instead.
- **Hiding mutes the browser.** Click Allow once in Settings > Permissions and it works for every browser. macOS calls the permission System Audio Recording; nothing is recorded. A call in that same browser goes silent too. Without the permission, Hide mutes the whole Mac.
- **Muting only the private tabs is optional.** It keeps the sound of a call in the same browser, in Safari and most Chromium browsers. It needs permission to control each browser, and Allow JavaScript from Apple Events turned on in it (View > Developer, or Settings > Developer in Safari). That setting lets any app you've allowed to control the browser run code in its pages. A player embedded from another site may keep playing.

## Privacy

Peep Show keeps no history. It doesn't log window titles, URLs or app names to disk, and makes no network connections. Its debug log line records counts only.

## Licence

MIT. See [LICENSE](LICENSE).
