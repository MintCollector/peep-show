import CoreGraphics
import Testing
@testable import PeepShowCore

private let size = CGSize(width: 1200, height: 800)
private let wide = CGRect(x: 0, y: 0, width: 5120, height: 1440)

private func parked(_ displays: [CGRect]) -> CGRect { CGRect(origin: Parking.spot(for: size, displays: displays)!, size: size) }

@Test func parkedWindowIsAwayOnOneDisplay() {
    #expect(Parking.isAway(parked([wide]), displays: [wide]))
}

// James's desk: a wide display with the laptop below it.
@Test func parkedWindowDoesntLandOnAnotherDisplay() {
    let laptop = CGRect(x: 1764, y: 1440, width: 1800, height: 1169)
    #expect(Parking.isAway(parked([wide, laptop]), displays: [wide, laptop]))
    let right = CGRect(x: 5120, y: 0, width: 1800, height: 2600)
    #expect(Parking.isAway(parked([wide, right]), displays: [wide, right]))
}

@Test func windowInViewIsntAway() {
    #expect(!Parking.isAway(CGRect(origin: CGPoint(x: 100, y: 100), size: size), displays: [wide]))
    #expect(!Parking.isAway(CGRect(origin: CGPoint(x: 5000, y: 100), size: size), displays: [wide]))
}

@Test func stripLeftByMacOSStillCountsAsAway() {
    #expect(Parking.isAway(CGRect(origin: CGPoint(x: 5080, y: 1400), size: size), displays: [wide]))
}
