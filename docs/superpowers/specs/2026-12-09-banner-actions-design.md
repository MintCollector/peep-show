# Banner: close button and live icons

## Why

When the banner fires, James wants to deal with it from the banner itself, without the menu or the
panic shortcut. He also wants to see at a glance what's live, without reading the words.

## Goals

- A button on the banner that closes the private windows it's warning about.
- Icons for all four triggers on the banner, with the live ones lit.

## Not goals

- Quitting the browser from the banner. It would end a call running in the same browser, like
  James's Meet in Ardia. The quit action stays an automatic option in Settings.
- Closing single tabs. Peep Show finds windows, not tabs.

## Anti-goals

- Wording that gives anything away if the banner were ever seen. The button never says "private".
- A button that could close a normal window or end a call.

## Approaches

One sensible way. Reuse the close action the menu and panic shortcut already use, and draw the
icons in the existing banner view. A separate floating control or a notification action would split
the warning across two places.

## Design

- **Button: "Close Windows"**, the prominent button, left of Dismiss.
  - It closes every private window found right now, the same as the panic shortcut: it rescans
    first, so one opened a moment ago goes too.
  - The banner stays up until the next check finds no private window, then goes away by itself.
    If the browser asks "close N tabs?", the banner stays until that's answered.
  - The test banner shows the button. It closes nothing there.
- **Icons: camera, mic, screen share, remote control**, in a row above the words.
  - Lit (full white) when that trigger is one of the banner's reasons. Dimmed (about 30%) otherwise.
  - A trigger turned off in Settings shows dimmed, like any other that isn't a reason.
  - The words line stays, so it still says which app uses each one.
  - On the test banner all four are lit.
- Both sizes of banner get both. The medium banner uses smaller icons.

## Left to the builder

- The exact SF Symbols and spacing.
- Updating the Settings preview and `make snapshots` so they show the new banner.
