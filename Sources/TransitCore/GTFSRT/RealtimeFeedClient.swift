import Foundation

/// Client for the keyless GTFS-Realtime feeds: subway line groups, LIRR,
/// Metro-North, and the camsys service-alert feeds. Feeds have no per-stop
/// query — we download the (small) feed and filter client-side.
public struct RealtimeFeedClient: Sendable {
    public var transport: any HTTPGetting

    public init(transport: any HTTPGetting) {
        self.transport = transport
    }

    public func feed(_ feed: MTAFeed) async throws -> RTFeed {
        try GtfsRealtime.decode(try await transport.get(feed.url))
    }

    /// Next arrivals at a stop, soonest first. `stopID` is the GTFS stop id
    /// including direction suffix where the feed uses one (e.g. "A07N").
    /// `route` filters (e.g. "F"); nil returns every route serving the stop.
    public func arrivals(
        at stopID: String,
        route: String? = nil,
        in feed: MTAFeed,
        now: Date = Date()
    ) async throws -> [Arrival] {
        let decoded = try await self.feed(feed)
        let mode: TransitMode = (feed == .lirr || feed == .metroNorth) ? .rail : .subway

        return decoded.tripUpdates.compactMap { trip -> Arrival? in
            if let route, trip.routeID?.uppercased() != route.uppercased() { return nil }
            guard let stopTime = trip.stopTimes.first(where: { $0.stopID == stopID }),
                  let seconds = stopTime.bestTime else { return nil }
            let expected = Date(timeIntervalSince1970: TimeInterval(seconds))
            guard expected >= now else { return nil }
            return Arrival(
                route: trip.routeID ?? "?",
                stopID: stopID,
                expected: expected,
                mode: mode
            )
        }
        .sorted { $0.expected < $1.expected }
    }

    /// Currently active alerts, optionally filtered to a route.
    public func activeAlerts(
        in feed: MTAFeed = .allAlerts,
        route: String? = nil,
        now: Date = Date()
    ) async throws -> [RTAlert] {
        let decoded = try await self.feed(feed)
        return decoded.alerts.filter { alert in
            guard alert.isActive(at: now) else { return false }
            if let route {
                return alert.routeIDs.contains { $0.caseInsensitiveCompare(route) == .orderedSame }
            }
            return true
        }
    }
}
