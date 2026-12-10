# Banner Close Button and Live Icons Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use my-powers:subagent-driven-development (recommended) or my-powers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The warning banner gets a "Close Windows" button and a row of four trigger icons, live ones lit.

**Architecture:** Which icons are lit is pure logic in PeepShowCore (tested). The view, the banner panel and AppModel wiring live in the PeepShow app target, which has no unit tests: check them with `make snapshots` and a live banner.

**Tech Stack:** Swift 6, SwiftUI, AppKit, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-09-banner-actions-design.md`

## Global Constraints

- Button label is exactly "Close Windows". No banner text says "private".
- Icon order: camera, mic, screen share, remote control. Lit = full white; dimmed = about 30% opacity.
- The test banner lights all four and its button closes nothing.

## Review Focus

- Pressing Close Windows on the test banner must not close real private windows.
- A sensor turned off in Settings is not a reason, so it shows dimmed even when live.
- The medium banner (440×110) must still fit title, icons, words and both buttons without clipping.
- After Close Windows, the banner must hide on its own once the rescan finds nothing (no Dismiss needed).
- An unchanged refresh must not rebuild the view (it would restart the flash): `BannerContent` stays `Equatable` with the new fields.

---

### Task 1: Lit sensors in core

**Files:**
- Modify: `Sources/PeepShowCore/Presentation.swift`
- Test: `Tests/PeepShowCoreTests/PresentationTests.swift`

**Interfaces:**
- Produces: `public enum BannerIcons { public static let order: [Sensor]; public static func lit(_ d: Decision) -> Set<Sensor> }`

- [ ] **Step 1: Write the failing tests**

```swift
@Test func bannerIconOrder() {
    #expect(BannerIcons.order == [.camera, .mic, .screen, .vnc])
}

@Test func bannerLightsOnlyReasons() {
    let d = Decision(level: .full, reasons: [LiveSensor(sensor: .mic, app: "a"), LiveSensor(sensor: .mic, app: "b"),
                                             LiveSensor(sensor: .screen, app: "zoom")], privateWindows: [])
    #expect(BannerIcons.lit(d) == [.mic, .screen])
    #expect(BannerIcons.lit(.quiet).isEmpty)
}
```

- [ ] **Step 2:** `make test` — expect a build failure: `BannerIcons` not found.
- [ ] **Step 3:** Implement `BannerIcons` in `Presentation.swift`: `lit` is `Set(d.reasons.map(\.sensor))`.
- [ ] **Step 4:** `make test` — all pass.
- [ ] **Step 5:** Commit: "Banner icons: which triggers are lit".

### Task 2: Banner view, button and wiring

**Files:**
- Modify: `Sources/PeepShow/WarningBanner.swift` (`BannerContent`, `WarningBanner`, `BannerView`)
- Modify: `Sources/PeepShow/AppModel.swift:50` (wire `onClose`), `showBanner()`
- Modify: `Sources/PeepShow/Snapshots.swift:40-50`

**Interfaces:**
- Consumes: `BannerIcons.order`, `BannerIcons.lit(_:)`
- Produces:
  - `BannerContent` gains `let lit: Set<Sensor>`; `init(_ d: Decision)` sets it from `BannerIcons.lit(d)`; `.test` lights all four.
  - `WarningBanner.onClose: () -> Void`
  - `BannerView` gains `lit: Set<Sensor>` and `close: () -> Void`.
  - `extension Sensor { var symbol: String }` in the app target: camera `video.fill`, mic `mic.fill`, screen `rectangle.on.rectangle`, vnc `cursorarrow.rays`.

- [ ] **Step 1:** `BannerView`: an `HStack` of the four `Image(systemName:)` in `BannerIcons.order`, above the reasons line, opacity 1 when lit and 0.3 otherwise, `.help` off (the panel never takes focus). Icon size 20 big, 13 medium. A `.borderedProminent` "Close Windows" button left of Dismiss, same control size.
- [ ] **Step 2:** `WarningBanner.show` passes `content.lit` and `close: { [weak self] in self?.onClose() }`.
- [ ] **Step 3:** `AppModel.init`: `banner.onClose = { [weak self] in self?.closeFromBanner() }`. `closeFromBanner()` does nothing while `testShowing`, else calls `closeAllPrivateWindows()`. The scanner's rescan then refreshes the decision, which hides the banner.
- [ ] **Step 4:** `Snapshots.swift`: pass `lit: [.screen, .mic]` and `close: {}`.
- [ ] **Step 5:** `make test` and `make snapshots` — build succeeds; look at `build/snapshots/banner-full*.png` and `banner-gentle*.png`: four icons, two lit, both buttons, nothing clipped. Also render the medium size once (temporary `WarningStyle` with `.medium`) and check it fits.
- [ ] **Step 6:** Commit: "Banner: Close Windows button and live icons".

### Task 3: Live check on James's Mac

- [ ] **Step 1:** Install with `make install` on the Mac.
- [ ] **Step 2:** `make test-warning` — the test banner shows all four lit; pressing Close Windows leaves an open Ardia private window alone.
- [ ] **Step 3:** With a Meet live and an Ardia private window open, press Close Windows: the private window closes, the Meet window stays, the banner goes away by itself.
