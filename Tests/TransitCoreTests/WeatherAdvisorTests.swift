import Foundation
import XCTest
@testable import TransitCore

final class WeatherAdvisorTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func sample(at s: TimeInterval, precip: Double = 0, feels: Double = 70) -> ForecastSample {
        ForecastSample(time: now.addingTimeInterval(s), precipitationChance: precip, feelsLikeF: feels)
    }

    func testUmbrellaWhenRainInsideWindow() {
        let advisor = WeatherAdvisor()
        let advice = advisor.advice(
            samples: [sample(at: 0), sample(at: 300, precip: 0.6), sample(at: 3600, precip: 0.9)],
            window: now...now.addingTimeInterval(600))
        XCTAssertTrue(advice.umbrella)
        // The 0.9 sample is outside the window and must not count.
        XCTAssertEqual(advice.peakPrecipitationChance, 0.6)
    }

    func testNoUmbrellaWhenRainIsAfterBoarding() {
        let advisor = WeatherAdvisor()
        let advice = advisor.advice(
            samples: [sample(at: 0), sample(at: 3600, precip: 0.9)],
            window: now...now.addingTimeInterval(600))
        XCTAssertFalse(advice.umbrella)
    }

    func testHeatTriggersMinimizeHeat() {
        let advisor = WeatherAdvisor()
        let advice = advisor.advice(
            samples: [sample(at: 60, feels: 92)],
            window: now...now.addingTimeInterval(600))
        XCTAssertEqual(advice.comfort, .minimizeHeat)
    }

    func testColdTriggersMinimizeCold() {
        let advisor = WeatherAdvisor()
        let advice = advisor.advice(
            samples: [sample(at: 60, feels: 12)],
            window: now...now.addingTimeInterval(600))
        XCTAssertEqual(advice.comfort, .minimizeCold)
    }

    func testEmptyWindowIsNormal() {
        let advice = WeatherAdvisor().advice(samples: [], window: now...now.addingTimeInterval(60))
        XCTAssertEqual(advice, WeatherAdvice(umbrella: false, comfort: .normal, peakPrecipitationChance: 0))
    }

    func testDepartureAdvisorShortensWaitInHeat() {
        let bus = Arrival(route: "B63", stopID: "308214", expected: now.addingTimeInterval(1200))
        let advisor = DepartureAdvisor(normalMargin: 300, shortestSafeMargin: 120)

        let normalLeave = advisor.leaveTime(for: bus, walkETA: 300, comfort: .normal)
        let hotLeave = advisor.leaveTime(for: bus, walkETA: 300, comfort: .minimizeHeat)

        // In heat we leave 3 min later and wait 3 min less.
        XCTAssertEqual(hotLeave.timeIntervalSince(normalLeave), 180)
        XCTAssertEqual(advisor.expectedWait(for: bus, walkETA: 300, leaving: normalLeave), 300)
        XCTAssertEqual(advisor.expectedWait(for: bus, walkETA: 300, leaving: hotLeave), 120)
    }
}
