import Foundation
import XCTest
@testable import TransitCore

final class SiriDecodingTests: XCTestCase {
    func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }

    func testDecodesArrivalsFromStopMonitoringFixture() throws {
        let arrivals = try SiriStopMonitoring.arrivals(
            fromJSON: fixture("stop-monitoring-b63"), stopID: "308214")

        // The third visit has no expected time and must be dropped.
        XCTAssertEqual(arrivals.count, 2)

        let first = try XCTUnwrap(arrivals.first)
        XCTAssertEqual(first.route, "B63")
        XCTAssertEqual(first.destination, "BAY RIDGE SHORE RD")
        XCTAssertEqual(first.stopID, "308214")
        XCTAssertEqual(first.stopsAway, 6)
        XCTAssertEqual(first.distanceText, "0.8 miles away")
        XCTAssertEqual(first.vehicleRef, "MTA NYCT_430")
        XCTAssertEqual(first.mode, .bus)

        // 12:06:30 -04:00
        let expected = try XCTUnwrap(SiriStopMonitoring.parseDate("2026-08-13T12:06:30.000-04:00"))
        XCTAssertEqual(first.expected, expected)
    }

    func testArrivalsSortedSoonestFirst() throws {
        let arrivals = try SiriStopMonitoring.arrivals(
            fromJSON: fixture("stop-monitoring-b63"), stopID: "308214")
        XCTAssertEqual(arrivals.map(\.vehicleRef), ["MTA NYCT_430", "MTA NYCT_441"])
    }

    func testFallsBackToLineRefWhenPublishedNameMissing() throws {
        let json = """
        {"Siri":{"ServiceDelivery":{"StopMonitoringDelivery":[{"MonitoredStopVisit":[
          {"MonitoredVehicleJourney":{"LineRef":"MTA NYCT_B63",
           "MonitoredCall":{"ExpectedArrivalTime":"2026-08-13T12:06:30.000-04:00"}}}
        ]}]}}}
        """
        let arrivals = try SiriStopMonitoring.arrivals(
            fromJSON: Data(json.utf8), stopID: "308214")
        XCTAssertEqual(arrivals.first?.route, "B63")
        XCTAssertEqual(arrivals.first?.stopID, "308214")
    }

    func testMalformedJSONThrows() {
        XCTAssertThrowsError(
            try SiriStopMonitoring.arrivals(fromJSON: Data("not json".utf8), stopID: "1")
        ) { error in
            XCTAssertEqual(error as? SiriDecodingError, .malformedResponse)
        }
    }

    func testEmptyDeliveryYieldsNoArrivals() throws {
        let json = #"{"Siri":{"ServiceDelivery":{"StopMonitoringDelivery":[]}}}"#
        let arrivals = try SiriStopMonitoring.arrivals(fromJSON: Data(json.utf8), stopID: "1")
        XCTAssertTrue(arrivals.isEmpty)
    }
}
