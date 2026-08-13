import Foundation
import XCTest
@testable import TransitCore

final class GtfsRealtimeTests: XCTestCase {
    func testDecodesTripUpdatesWithStopTimes() throws {
        let data = RTFixture.feed(tripUpdates: [
            RTFixture.tripUpdate(tripID: "123456_F..N", routeID: "F", stops: [
                RTFixture.stopTimeUpdate(stopID: "F20N", arrival: 1_800_000_600),
                RTFixture.stopTimeUpdate(stopID: "F18N", arrival: 1_800_000_780, departure: 1_800_000_800),
            ]),
        ])

        let feed = try GtfsRealtime.decode(data)
        XCTAssertEqual(feed.tripUpdates.count, 1)
        let trip = try XCTUnwrap(feed.tripUpdates.first)
        XCTAssertEqual(trip.routeID, "F")
        XCTAssertEqual(trip.tripID, "123456_F..N")
        XCTAssertEqual(trip.stopTimes.map(\.stopID), ["F20N", "F18N"])
        XCTAssertEqual(trip.stopTimes.first?.bestTime, 1_800_000_600)
    }

    func testDecodesAlertsWithRoutesAndPeriods() throws {
        let data = RTFixture.feed(alerts: [
            RTFixture.alert(
                header: "Delays on F trains",
                body: "Signal problems at Jay St-MetroTech",
                routeIDs: ["F", "G"],
                periods: [(1_800_000_000, 1_800_010_000)]),
        ])

        let feed = try GtfsRealtime.decode(data)
        let alert = try XCTUnwrap(feed.alerts.first)
        XCTAssertEqual(alert.header, "Delays on F trains")
        XCTAssertEqual(alert.body, "Signal problems at Jay St-MetroTech")
        XCTAssertEqual(alert.routeIDs, ["F", "G"])
        XCTAssertTrue(alert.isActive(at: Date(timeIntervalSince1970: 1_800_005_000)))
        XCTAssertFalse(alert.isActive(at: Date(timeIntervalSince1970: 1_800_020_000)))
    }

    func testAlertWithNoPeriodsIsAlwaysActive() throws {
        let data = RTFixture.feed(alerts: [RTFixture.alert(header: "Elevator outage")])
        let alert = try XCTUnwrap(try GtfsRealtime.decode(data).alerts.first)
        XCTAssertTrue(alert.isActive(at: Date(timeIntervalSince1970: 0)))
    }

    func testUnknownFieldsAreSkipped() throws {
        // NYCT extensions and future fields must not break decoding: append
        // an unknown length-delimited field (1001) and an unknown varint (99).
        var tripUpdate = RTFixture.tripUpdate(tripID: "t", routeID: "A", stops: [
            RTFixture.stopTimeUpdate(stopID: "A07N", arrival: 1_800_000_000),
        ])
        tripUpdate += Proto.bytesField(1001, Array("nyct-extension".utf8))
        tripUpdate += Proto.varintField(99, 7)

        let feed = try GtfsRealtime.decode(RTFixture.feed(tripUpdates: [tripUpdate]))
        XCTAssertEqual(feed.tripUpdates.first?.stopTimes.first?.stopID, "A07N")
    }

    func testEmptyFeedDecodes() throws {
        let feed = try GtfsRealtime.decode(RTFixture.feed())
        XCTAssertTrue(feed.tripUpdates.isEmpty)
        XCTAssertTrue(feed.alerts.isEmpty)
    }

    func testEveryRouteMapsToAFeed() {
        for route in ["1", "7", "GS", "A", "C", "E", "B", "D", "F", "M", "G",
                      "J", "Z", "N", "Q", "R", "W", "L", "SIR", "LIRR", "MNR"] {
            XCTAssertNotNil(MTAFeed.feed(forRoute: route), "no feed for \(route)")
        }
        XCTAssertEqual(MTAFeed.feed(forRoute: "f"), .subwayBDFM)
        XCTAssertEqual(MTAFeed.feed(forRoute: "LIRR"), .lirr)
        XCTAssertNil(MTAFeed.feed(forRoute: "B63")) // buses use SIRI, not these feeds
    }

    func testFeedURLsAreWellFormed() {
        for feed in MTAFeed.allCases {
            XCTAssertEqual(feed.url.host, "api-endpoint.mta.info")
            XCTAssertTrue(feed.url.absoluteString.hasPrefix(MTAFeed.baseURL))
        }
        XCTAssertEqual(
            MTAFeed.lirr.url.absoluteString,
            "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/lirr%2Fgtfs-lirr")
    }

    func testRealtimeClientFiltersStopAndRoute() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let data = RTFixture.feed(tripUpdates: [
            RTFixture.tripUpdate(tripID: "a", routeID: "F", stops: [
                RTFixture.stopTimeUpdate(stopID: "F20N", arrival: 1_800_000_600),
            ]),
            RTFixture.tripUpdate(tripID: "b", routeID: "G", stops: [
                RTFixture.stopTimeUpdate(stopID: "F20N", arrival: 1_800_000_300),
            ]),
            RTFixture.tripUpdate(tripID: "c", routeID: "F", stops: [
                RTFixture.stopTimeUpdate(stopID: "F20N", arrival: 1_799_999_000), // already gone
            ]),
        ])
        let client = RealtimeFeedClient(transport: StubTransport(data: data, record: { _ in }))

        let all = try await client.arrivals(at: "F20N", in: .subwayBDFM, now: now)
        XCTAssertEqual(all.map(\.route), ["G", "F"]) // soonest first, past dropped

        let fOnly = try await client.arrivals(at: "F20N", route: "F", in: .subwayBDFM, now: now)
        XCTAssertEqual(fOnly.count, 1)
        XCTAssertEqual(fOnly.first?.mode, .subway)
    }

    func testActiveAlertsFilterByRoute() async throws {
        let now = Date(timeIntervalSince1970: 1_800_005_000)
        let data = RTFixture.feed(alerts: [
            RTFixture.alert(header: "F delays", routeIDs: ["F"], periods: [(1_800_000_000, nil)]),
            RTFixture.alert(header: "L suspended", routeIDs: ["L"], periods: [(1_800_000_000, nil)]),
            RTFixture.alert(header: "Old news", routeIDs: ["F"], periods: [(0, 100)]),
        ])
        let client = RealtimeFeedClient(transport: StubTransport(data: data, record: { _ in }))

        let alerts = try await client.activeAlerts(route: "F", now: now)
        XCTAssertEqual(alerts.map(\.header), ["F delays"])
    }
}
