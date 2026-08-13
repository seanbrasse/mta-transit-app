import Foundation
import XCTest
@testable import TransitCore

final class CatchabilityTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func arrival(inSeconds s: TimeInterval) -> Arrival {
        Arrival(route: "B63", stopID: "308214", expected: now.addingTimeInterval(s))
    }

    func testLabelsMakeableTightAndMissed() {
        let engine = CatchabilityEngine(buffer: 60)
        // Walk is 5 min. Bus in 8 min: 3 min slack -> makeable.
        // Bus in 5.5 min: 30s slack -> tight. Bus in 4 min: negative -> missed.
        let labeled = engine.label(
            [arrival(inSeconds: 480), arrival(inSeconds: 330), arrival(inSeconds: 240)],
            walkETA: 300, now: now)
        XCTAssertEqual(labeled.map(\.label), [.makeable, .tight, .missed])
    }

    func testExactBufferBoundaryIsMakeable() {
        let engine = CatchabilityEngine(buffer: 60)
        let labeled = engine.label([arrival(inSeconds: 360)], walkETA: 300, now: now)
        XCTAssertEqual(labeled.first?.label, .makeable)
        XCTAssertEqual(labeled.first?.slack, 60)
    }

    func testZeroSlackIsTightNotMissed() {
        let engine = CatchabilityEngine(buffer: 60)
        let labeled = engine.label([arrival(inSeconds: 300)], walkETA: 300, now: now)
        XCTAssertEqual(labeled.first?.label, .tight)
    }

    func testAccessTimeShiftsLabels() {
        // Same bus, but 90s of fare gates and stairs makes it unreachable.
        let plain = CatchabilityEngine(buffer: 60)
        let station = CatchabilityEngine(buffer: 60, accessTime: 90)
        let bus = [arrival(inSeconds: 330)]
        XCTAssertEqual(plain.label(bus, walkETA: 300, now: now).first?.label, .tight)
        XCTAssertEqual(station.label(bus, walkETA: 300, now: now).first?.label, .missed)
    }

    func testFirstCatchableSkipsMissed() {
        let engine = CatchabilityEngine(buffer: 60)
        let result = engine.firstCatchable(
            [arrival(inSeconds: 120), arrival(inSeconds: 330), arrival(inSeconds: 700)],
            walkETA: 300, now: now)
        XCTAssertEqual(result?.arrival.expected, now.addingTimeInterval(330))
        XCTAssertEqual(result?.label, .tight)
    }

    func testFirstCatchableNilWhenAllMissed() {
        let engine = CatchabilityEngine(buffer: 60)
        XCTAssertNil(engine.firstCatchable(
            [arrival(inSeconds: 60), arrival(inSeconds: 120)],
            walkETA: 600, now: now))
    }
}
