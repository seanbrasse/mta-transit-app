import Foundation
import XCTest
@testable import TransitCore

final class ArriveByTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func trip(boardIn: TimeInterval, rideMinutes: Double) -> TripOption {
        TripOption(
            route: "B63",
            boardStopID: "308214",
            boardTime: now.addingTimeInterval(boardIn),
            arriveStopID: "308300",
            arriveTime: now.addingTimeInterval(boardIn + rideMinutes * 60))
    }

    func testPicksLatestTripThatMeetsTarget() {
        // Target: 40 min out. 20-min ride. Boarding at +5, +12, +18 all make
        // it; +25 arrives at +45 and misses. Latest making it = +18.
        let planner = ArriveByPlanner(walkToStop: 120, buffer: 60)
        let options = [
            trip(boardIn: 300, rideMinutes: 20),
            trip(boardIn: 720, rideMinutes: 20),
            trip(boardIn: 1080, rideMinutes: 20),
            trip(boardIn: 1500, rideMinutes: 20),
        ]
        let plan = planner.plan(target: now.addingTimeInterval(2400), options: options, now: now)

        XCTAssertEqual(plan?.trip.boardTime, now.addingTimeInterval(1080))
        XCTAssertEqual(plan?.meetsTarget, true)
        // Early by 2 min: arrives +38 against a +40 target.
        XCTAssertEqual(plan?.lateBy, -120)
        // leaveBy = board - walk - buffer.
        XCTAssertEqual(plan?.leaveBy, now.addingTimeInterval(1080 - 180))
    }

    func testHonestLateVerdictWhenNothingMakesIt() {
        let planner = ArriveByPlanner(walkToStop: 120, buffer: 60)
        let options = [
            trip(boardIn: 600, rideMinutes: 30),   // arrives +40
            trip(boardIn: 1200, rideMinutes: 30),  // arrives +50
        ]
        // Target 35 min out — best option is 5 min late, and we say so.
        let plan = planner.plan(target: now.addingTimeInterval(2100), options: options, now: now)

        XCTAssertEqual(plan?.meetsTarget, false)
        XCTAssertEqual(plan?.trip.boardTime, now.addingTimeInterval(600))
        XCTAssertEqual(plan?.lateBy, 300)
    }

    func testUnboardableTripsAreExcluded() {
        // Board in 2 min but the walk is 5 — can't be caught, even though
        // it would arrive on time.
        let planner = ArriveByPlanner(walkToStop: 300, buffer: 60)
        let options = [
            trip(boardIn: 120, rideMinutes: 10),
            trip(boardIn: 900, rideMinutes: 10),
        ]
        let plan = planner.plan(target: now.addingTimeInterval(1800), options: options, now: now)
        XCTAssertEqual(plan?.trip.boardTime, now.addingTimeInterval(900))
    }

    func testNilWhenNothingBoardable() {
        let planner = ArriveByPlanner(walkToStop: 600, buffer: 60)
        XCTAssertNil(planner.plan(
            target: now.addingTimeInterval(1800),
            options: [trip(boardIn: 120, rideMinutes: 10)],
            now: now))
    }
}
