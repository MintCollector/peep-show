# Banner Looks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use my-powers:subagent-driven-development (recommended) or my-powers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each warning level picks one of four banner looks: Notification card, Capsule, Alert, Bold.

**Architecture:** The look is a setting in PeepShowCore (tested). One SwiftUI banner view switches on it; the panel sizes itself to the view and places itself per look. Settings gets a Look picker. The spike file `Sources/PeepShow/BannerConcepts.swift` is the visual reference and is deleted at the end.

**Tech Stack:** Swift 6, SwiftUI, AppKit (NSVisualEffectView), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-09-banner-looks-design.md`

## Global Constraints

- Defaults: Full alarm = `.alert`, Gentle = `.card`. Saved settings without a look get these, not Bold.
- Size and Position apply to Bold only; Settings shows those rows only for Bold.
- Colour is the accent in card, capsule and alert (live icons, dot, Close Windows); Bold keeps it as background.
- Every look shows the four trigger icons and both buttons ("Close Windows", "Dismiss"). No text says "private".
- Card and alert use behind-window frosted glass and follow light/dark mode; the capsule is always black.

## Review Focus

- A yellow accent on light frosted glass must stay readable (icons and Close Windows label).
- A long custom headline must not push the buttons off the capsule (560 wide).
- A banner on a secondary display places itself on that display's visible frame, not the main one's.
- Switching a level's look while its banner shows must rebuild and re-place the panel.
- Flash off: nothing pulses in any look.

---

### Task 1: The look setting

**Files:**
- Modify: `Sources/PeepShowCore/Settings.swift`
- Test: `Tests/PeepShowCoreTests/WarningStyleTests.swift`

**Interfaces:**
- Produces:
  - `public enum BannerLook: String, Codable, CaseIterable, Sendable { case card, capsule, alert, bold; public var usesSizeAndPosition: Bool }`
  - `WarningStyle.look: BannerLook?` (nil = level default); `WarningStyle.full.look == .alert`, `.gentle.look == .card`
  - `Settings.look(for: Level) -> BannerLook`

- [ ] **Step 1: Failing tests**

```swift
@Test func defaultLooks() {
    #expect(Settings.defaults.look(for: .full) == .alert)
    #expect(Settings.defaults.look(for: .gentle) == .card)
}

@Test func savedStylesWithoutALookGetTheLevelDefault() throws {
    var old = Settings.defaults
    old.styles[.full]?.look = nil
    old.styles[.gentle]?.look = nil
    let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(old))
    #expect(back.look(for: .full) == .alert)
    #expect(back.look(for: .gentle) == .card)
}

@Test func lookRoundTrips() throws {
    var s = Settings.defaults
    s.styles[.gentle]?.look = .capsule
    let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
    #expect(back.look(for: .gentle) == .capsule)
}

@Test func onlyBoldUsesSizeAndPosition() {
    #expect(BannerLook.allCases.filter(\.usesSizeAndPosition) == [.bold])
}
```

- [ ] **Step 2:** `make test` — build fails: `BannerLook` not found.
- [ ] **Step 3:** Implement. `WarningStyle.init(from:)` decodes `look` with `decodeIfPresent`.
- [ ] **Step 4:** `make test` — all pass.
- [ ] **Step 5:** Commit "Banner look setting, per level".

### Task 2: The four looks on screen

**Files:**
- Create: `Sources/PeepShow/BannerLooks.swift` (card, capsule, alert views; glass; pulsing dot)
- Modify: `Sources/PeepShow/WarningBanner.swift` (`show` takes the look; frame per look; `BannerView` dispatches)
- Modify: `Sources/PeepShow/AppModel.swift` (`show` passes `settings.look(for: level)`)
- Modify: `Sources/PeepShow/Snapshots.swift` (render `banner-<look>-light/dark` for all four)

**Interfaces:**
- Consumes: `BannerLook`, `Settings.look(for:)`, `BannerIcons`, `Sensor.symbol`
- Produces: `WarningBanner.show(_ content: BannerContent, placement: BannerPlacement, style: WarningStyle, look: BannerLook)`; `BannerView` gains `look: BannerLook`.

- [ ] **Step 1:** Views follow `BannerConcepts.swift` (A = card, B = capsule, C = alert), with the accent from `style.color.swiftUI` in place of red, the headline from `style.displayText`, and the real `close`/`dismiss` closures. Glass = an `NSViewRepresentable` `NSVisualEffectView` (`.behindWindow`, `.active`, material `.popover`) clipped to the shape. Flash pulses the dot (card, capsule) or the lit icons' glow (alert).
- [ ] **Step 2:** `WarningBanner.show`: for Bold keep `frame(on:size:position:)`; otherwise size = `NSHostingView.fittingSize`, origin per look on `screen.visibleFrame` (card: right 16, top 12; capsule: centred, top 12; alert: centred). The unchanged-content early return compares `look` too.
- [ ] **Step 3:** `make test && make snapshots` — build passes; view each `banner-*.png`: nothing clipped, accent visible, yellow readable (render one yellow card to check).
- [ ] **Step 4:** Commit "Banner: notification card, capsule and alert looks".

### Task 3: Settings

**Files:**
- Modify: `Sources/PeepShow/Settings/WarningPane.swift`

- [ ] **Step 1:** A segmented "Look" picker (Card, Capsule, Alert, Bold) as the first row of the level's card, bound to `styles[level].look` with the level default when nil. Size and Position rows only when `look.usesSizeAndPosition`. `StylePreview` draws a small version of the chosen look.
- [ ] **Step 2:** `make snapshots` — view `warning-light.png` / `warning-dark.png`.
- [ ] **Step 3:** Delete `BannerConcepts.swift` and its call in `Snapshots.swift`. `make test` passes.
- [ ] **Step 4:** Commit "Settings: pick each level's banner look".

### Task 4: Live check on James's Mac

- [ ] Install; `make test-warning` and `LEVEL=gentle make test-warning`: alert and card show with real frosted glass over his desktop, in his current light/dark mode; buttons take one click.
