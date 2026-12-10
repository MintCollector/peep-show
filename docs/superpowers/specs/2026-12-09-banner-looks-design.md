# Banner looks

## Why

James finds the banner "not very Apple": a big solid slab of colour with a cartoon face looks out of
place on a Mac. He liked all three Apple-style renders (a notification card, a dark capsule and an
alert) and wants each as an option.

## Goals

- Four looks to pick from, per warning level: **Notification card**, **Capsule**, **Alert**, and
  today's slab as **Bold**.
- The Apple-style looks use frosted glass or black, with colour only as an accent.

## Not goals

- New triggers, actions or sounds. The button and icons from the last change stay in every look.

## Anti-goals

- A look so quiet you miss it mid-call. Every look keeps the live icons and the Close Windows button.
- Any wording that says "private". The text setting stays the headline in every look.

## Approaches

- **One banner view that switches on the look** (picked). Each look is its own small view. The panel
  sizes itself to the view and places itself where the look belongs. One panel, one set of timers,
  one place for the close and dismiss wiring.
- A separate panel per look: no gain, and three copies of the raise timer and wiring.

## Design

- **Setting:** `WarningStyle.look`: `card`, `capsule`, `alert` or `bold`.
  - Defaults: **Full alarm = Alert, Gentle = Notification card.**
  - Settings saved before this have no look. They get the new defaults, not Bold, because the point
    is to move off the slab.
- **The look sets size and position**, as in the renders:
  - Card: about 400 wide, top right, under the menu bar.
  - Capsule: about 560 × 46, top centre, under the menu bar.
  - Alert: about 290 wide, centred.
  - Bold: uses the Size and Position settings, as today. Settings shows those two rows only for Bold.
- **Colour is the accent** in the new looks: the live icons, the dot, and the Close Windows button.
  Bold keeps using it as the background.
- **Glass:** the card and alert use the system's frosted material and follow light or dark mode.
  The capsule is always black.
- **Flash:** in the new looks, the dot (card, capsule) or the icon's glow (alert) pulses, not the
  whole banner.
- **Content in each look:**
  - Card: icon, headline with dot, reasons line, apps line, icons, both buttons.
  - Capsule: dot, headline, icons, both buttons. No reasons or apps line: no room.
  - Alert: icon, headline, icons, reasons, apps, Close Windows; Dismiss is an ✕ in the top-left corner.
  - Bold: as today.
- **Settings:** a Look picker at the top of each level, and the preview draws the chosen look.
- **Snapshots:** `make snapshots` renders every look.

## Left to the builder

- Exact spacing, font sizes and corner radii, following the renders.
- How the Settings preview draws each look at its small size.
