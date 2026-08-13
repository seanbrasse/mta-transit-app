import Foundation
import XCTest
@testable import TransitCore

final class FareEngineTests: XCTestCase {
    // A fixed Monday 08:00 UTC anchor (2027-01-18T08:00:00Z).
    let monday = Date(timeIntervalSince1970: 1_800_259_200)

    var utcCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func ride(hoursFromStart h: Double, _ fareClass: FareClass = .subwayLocalBus,
              route: String = "F", mode: TransitMode = .subway, custom: Int? = nil) -> Ride {
        Ride(date: monday.addingTimeInterval(h * 3600), fareClass: fareClass,
             route: route, mode: mode, customFareCents: custom)
    }

    func testFullFareCharges() {
        let charges = FareEngine().charge([ride(hoursFromStart: 0), ride(hoursFromStart: 5)])
        XCTAssertEqual(charges.map(\.chargedCents), [300, 300])
        XCTAssertEqual(charges.map(\.reason), [.fullFare, .fullFare])
    }

    func testBusToSubwayTransferIsFree() {
        let charges = FareEngine().charge([
            ride(hoursFromStart: 0, route: "B63", mode: .bus),
            ride(hoursFromStart: 1, route: "F", mode: .subway),
        ])
        XCTAssertEqual(charges.map(\.chargedCents), [300, 0])
        XCTAssertEqual(charges[1].reason, .freeTransfer)
    }

    func testSubwayToSubwayIsNotATransfer() {
        let charges = FareEngine().charge([
            ride(hoursFromStart: 0, route: "F", mode: .subway),
            ride(hoursFromStart: 1, route: "A", mode: .subway),
        ])
        XCTAssertEqual(charges.map(\.chargedCents), [300, 300])
    }

    func testTransferWindowExpires() {
        let charges = FareEngine().charge([
            ride(hoursFromStart: 0, route: "B63", mode: .bus),
            ride(hoursFromStart: 2.5, route: "F", mode: .subway),
        ])
        XCTAssertEqual(charges.map(\.chargedCents), [300, 300])
    }

    func testOneTransferPerPaidFare() {
        // bus -> subway (free) -> bus again: the third leg needs a new fare.
        let charges = FareEngine().charge([
            ride(hoursFromStart: 0, route: "B63", mode: .bus),
            ride(hoursFromStart: 0.5, route: "F", mode: .subway),
            ride(hoursFromStart: 1.0, route: "B67", mode: .bus),
        ])
        XCTAssertEqual(charges.map(\.chargedCents), [300, 0, 300])
    }

    func testWeeklyCapKicksIn() {
        // 13 spaced-out subway rides in one week: 11 full, a 12th partial to
        // hit $35 exactly, the 13th free.
        let rides = (0..<13).map { ride(hoursFromStart: Double($0) * 5) }
        let charges = FareEngine().charge(rides)

        XCTAssertEqual(charges.prefix(11).map(\.chargedCents), Array(repeating: 300, count: 11))
        XCTAssertEqual(charges[11].chargedCents, 200) // 3300 + 200 = 3500 cap
        XCTAssertEqual(charges[11].reason, .partiallyCapped)
        XCTAssertEqual(charges[12].chargedCents, 0)
        XCTAssertEqual(charges[12].reason, .capped)
        XCTAssertEqual(charges.reduce(0) { $0 + $1.chargedCents }, 3500)
    }

    func testCapWindowRolls() {
        // Ride 12 times on day 1 (capped week spend), then once 8 days later:
        // the window has rolled, full fare again.
        var rides = (0..<12).map { ride(hoursFromStart: Double($0) * 2.5) }
        rides.append(ride(hoursFromStart: 8 * 24))
        let charges = FareEngine().charge(rides)
        XCTAssertEqual(charges.last?.chargedCents, 300)
        XCTAssertEqual(charges.last?.reason, .fullFare)
    }

    func testExpressBusRaisesTheCap() {
        // An express ride in the window switches to the higher cap, so a
        // subway ride after $35 of spend still charges.
        var rides = (0..<11).map { ride(hoursFromStart: Double($0) * 5) } // $33
        rides.append(ride(hoursFromStart: 60, .expressBus, route: "SIM1", mode: .bus)) // $7.25 -> $40.25
        rides.append(ride(hoursFromStart: 70)) // subway, would be capped at $35, not at $67
        let charges = FareEngine().charge(rides)
        XCTAssertEqual(charges[11].chargedCents, 725)
        XCTAssertEqual(charges[12].chargedCents, 300)
        XCTAssertEqual(charges.reduce(0) { $0 + $1.chargedCents }, 3300 + 725 + 300)
    }

    func testCommuterRailUsesCustomFareAndSkipsCap() {
        let charges = FareEngine().charge([
            ride(hoursFromStart: 0, .commuterRail, route: "LIRR Babylon", mode: .rail, custom: 1150),
            ride(hoursFromStart: 10, .commuterRail, route: "LIRR Babylon", mode: .rail, custom: 1150),
        ])
        XCTAssertEqual(charges.map(\.chargedCents), [1150, 1150])
    }

    func testCostReportDailyWeeklyMonthlyAndByRoute() {
        let engine = FareEngine()
        let report = CostReport(calendar: utcCalendar)
        let rides = [
            ride(hoursFromStart: 0, route: "F"),                      // Mon
            ride(hoursFromStart: 8, route: "F"),                      // Mon
            ride(hoursFromStart: 24, route: "B63", mode: .bus),       // Tue
            ride(hoursFromStart: 24 * 6, route: "F"),                 // Sun
            ride(hoursFromStart: 24 * 40, .commuterRail, route: "LIRR Babylon", mode: .rail, custom: 1150),
        ]
        let charges = engine.charge(rides)

        XCTAssertEqual(report.totalCents(charges, onDay: monday), 600)
        // Gregorian weeks start Sunday: Mon+Mon+Tue in this week (900); the
        // ride 6 days later is the following Sunday, i.e. the next week.
        XCTAssertEqual(report.totalCents(charges, inWeekOf: monday), 900)
        XCTAssertEqual(report.totalCents(charges, inWeekOf: monday.addingTimeInterval(6 * 86_400)), 300)
        XCTAssertEqual(report.totalCents(charges, inMonthOf: monday), 1200)
        XCTAssertEqual(
            report.totalCents(charges, inMonthOf: monday.addingTimeInterval(40 * 86_400)), 1150)

        let byRoute = report.byRoute(charges)
        XCTAssertEqual(byRoute.first?.route, "LIRR Babylon")
        XCTAssertEqual(byRoute.first?.cents, 1150)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: byRoute.map { ($0.route, $0.cents) })["F"], 900)
    }
}
