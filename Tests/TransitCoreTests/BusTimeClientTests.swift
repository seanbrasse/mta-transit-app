import Foundation
import XCTest
@testable import TransitCore

/// Transport stub that records the requested URL and returns canned data.
struct StubTransport: HTTPGetting {
    let data: Data
    let record: @Sendable (URL) -> Void

    func get(_ url: URL) async throws -> Data {
        record(url)
        return data
    }
}

final class BusTimeClientTests: XCTestCase {
    func testBuildsStopMonitoringURLFromStopCode() throws {
        let client = BusTimeClient(apiKey: "test-key", transport: StubTransport(data: Data(), record: { _ in }))
        let url = try client.url(stopCode: "308214", route: "B63")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.host, "bustime.mta.info")
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        XCTAssertEqual(query["key"], "test-key")
        XCTAssertEqual(query["MonitoringRef"], "308214")
        XCTAssertEqual(query["OperatorRef"], "MTA")
        XCTAssertEqual(query["LineRef"], "MTA NYCT_B63")
    }

    func testOmitsLineRefWithoutRouteFilter() throws {
        let client = BusTimeClient(apiKey: "k", transport: StubTransport(data: Data(), record: { _ in }))
        let url = try client.url(stopCode: "308214", route: nil)
        XCTAssertFalse(url.absoluteString.contains("LineRef"))
    }

    func testFetchesAndDecodesArrivals() async throws {
        let fixtureURL = try XCTUnwrap(Bundle.module.url(forResource: "stop-monitoring-b63", withExtension: "json"))
        let data = try Data(contentsOf: fixtureURL)

        let requested = LockedBox<URL?>(nil)
        let client = BusTimeClient(
            apiKey: "k",
            transport: StubTransport(data: data, record: { requested.set($0) }))

        let arrivals = try await client.arrivals(stopCode: "308214", route: "B63")
        XCTAssertEqual(arrivals.count, 2)
        XCTAssertEqual(arrivals.first?.route, "B63")
        XCTAssertTrue(requested.get()?.absoluteString.contains("MonitoringRef=308214") ?? false)
    }
}

/// Tiny thread-safe box so the @Sendable record closure can write state.
final class LockedBox<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ value: T) { self.value = value }
    func set(_ new: T) { lock.lock(); value = new; lock.unlock() }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
}
