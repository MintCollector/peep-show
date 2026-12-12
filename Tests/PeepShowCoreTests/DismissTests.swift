import Foundation
import Testing
@testable import PeepShowCore

private let t0 = Date(timeIntervalSince1970: 1000)
private let sharing = snap([zoomShare], [safariPrivate])

private func dismissed(_ choice: DismissChoice) -> WarningEngine {
    var e = WarningEngine()
    _ = e.evaluate(sharing, settings: .defaults, now: t0)
    e.dismiss(until: choice.until(from: t0))
    return e
}

// James: dismiss for 5 minutes, or until next time.
@Test func fiveMinuteDismissComesBack() {
    var e = dismissed(.fiveMinutes)
    #expect(e.evaluate(sharing, settings: .defaults, now: t0 + 299).level == .none)
    #expect(e.evaluate(sharing, settings: .defaults, now: t0 + 300).level == .full)
    #expect(e.dismissedUntil == nil)
}

@Test func untilNextTimeDoesntComeBackByItself() {
    var e = dismissed(.untilNextTime)
    #expect(e.evaluate(sharing, settings: .defaults, now: t0 + 86_400).level == .none)
}

@Test func fiveMinuteDismissSurvivesADropOut() {
    var e = dismissed(.fiveMinutes)
    _ = e.evaluate(snap([], [safariPrivate]), settings: .defaults, now: t0 + 60)
    #expect(e.evaluate(sharing, settings: .defaults, now: t0 + 61).level == .none)
    var next = dismissed(.untilNextTime)
    _ = next.evaluate(snap([], [safariPrivate]), settings: .defaults, now: t0 + 60)
    #expect(next.evaluate(sharing, settings: .defaults, now: t0 + 61).level == .full)
}

@Test func somethingNewWarnsDuringTheFiveMinutes() {
    var e = dismissed(.fiveMinutes)
    #expect(e.evaluate(snap([zoomShare], [safariPrivate, arcPrivate]), settings: .defaults, now: t0 + 60).level == .full)
    #expect(e.dismissedUntil == nil)
}
