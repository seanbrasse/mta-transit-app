import Foundation

/// A transit mode we can show arrivals for.
public enum TransitMode: String, Codable, Sendable {
    case bus
    case subway
    /// LIRR / Metro-North.
    case rail
}

/// A predicted (or scheduled) vehicle arrival at a specific stop.
public struct Arrival: Equatable, Sendable {
    /// Human route name, e.g. "B63" or "F".
    public var route: String
    /// Headsign / destination shown on the vehicle.
    public var destination: String?
    /// The stop this arrival is for (MTA stop code for buses, GTFS stop id for subway).
    public var stopID: String
    /// Best available arrival time. Real-time when the feed has one.
    public var expected: Date
    /// Bus feeds report progress in stops; nil when unknown (e.g. subway).
    public var stopsAway: Int?
    /// Rider-facing distance text from the feed, e.g. "1.2 miles away".
    public var distanceText: String?
    /// Feed's vehicle identifier, for Live Activities that follow one vehicle.
    public var vehicleRef: String?
    public var mode: TransitMode

    public init(
        route: String,
        destination: String? = nil,
        stopID: String,
        expected: Date,
        stopsAway: Int? = nil,
        distanceText: String? = nil,
        vehicleRef: String? = nil,
        mode: TransitMode = .bus
    ) {
        self.route = route
        self.destination = destination
        self.stopID = stopID
        self.expected = expected
        self.stopsAway = stopsAway
        self.distanceText = distanceText
        self.vehicleRef = vehicleRef
        self.mode = mode
    }
}

/// A single-seat trip option: board at an origin stop, ride to a destination
/// stop. Times are the best available prediction (real-time first, schedule
/// beyond the real-time horizon).
public struct TripOption: Equatable, Sendable {
    public var route: String
    public var boardStopID: String
    public var boardTime: Date
    public var arriveStopID: String
    public var arriveTime: Date

    public init(route: String, boardStopID: String, boardTime: Date, arriveStopID: String, arriveTime: Date) {
        self.route = route
        self.boardStopID = boardStopID
        self.boardTime = boardTime
        self.arriveStopID = arriveStopID
        self.arriveTime = arriveTime
    }
}
