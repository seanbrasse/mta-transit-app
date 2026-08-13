import Foundation

/// Decoded GTFS-Realtime feed content — the subset the app uses: trip
/// updates (predicted stop times) and service alerts. Field numbers follow
/// gtfs-realtime.proto; NYCT extension fields are skipped harmlessly.
public struct RTFeed: Equatable, Sendable {
    public var tripUpdates: [RTTripUpdate] = []
    public var alerts: [RTAlert] = []
}

public struct RTTripUpdate: Equatable, Sendable {
    public var tripID: String?
    public var routeID: String?
    public var stopTimes: [RTStopTime] = []
}

public struct RTStopTime: Equatable, Sendable {
    public var stopID: String?
    /// Unix seconds; arrival preferred, departure as fallback.
    public var arrival: Int64?
    public var departure: Int64?

    public var bestTime: Int64? { arrival ?? departure }
}

public struct RTAlert: Equatable, Sendable {
    public var header: String?
    public var body: String?
    public var routeIDs: [String] = []
    public var stopIDs: [String] = []
    /// Unix-second ranges; nil end = open-ended.
    public var activePeriods: [(start: Int64?, end: Int64?)] = []

    public static func == (lhs: RTAlert, rhs: RTAlert) -> Bool {
        lhs.header == rhs.header && lhs.body == rhs.body
            && lhs.routeIDs == rhs.routeIDs && lhs.stopIDs == rhs.stopIDs
            && lhs.activePeriods.elementsEqual(rhs.activePeriods, by: { $0 == $1 })
    }

    /// Active at `date` if any period contains it (or the alert has no periods).
    public func isActive(at date: Date) -> Bool {
        guard !activePeriods.isEmpty else { return true }
        let t = Int64(date.timeIntervalSince1970)
        return activePeriods.contains { period in
            (period.start.map { $0 <= t } ?? true) && (period.end.map { t <= $0 } ?? true)
        }
    }
}

public enum GtfsRealtime {
    /// Decode a binary FeedMessage.
    public static func decode(_ data: Data) throws -> RTFeed {
        var feed = RTFeed()
        var reader = ProtobufReader(data)
        while let (field, wire) = reader.nextField() {
            // FeedMessage.entity = 2
            if field == 2, wire == .lengthDelimited {
                parseEntity(try reader.lengthDelimited(), into: &feed)
            } else {
                try reader.skip(wire)
            }
        }
        return feed
    }

    private static func parseEntity(_ bytes: [UInt8], into feed: inout RTFeed) {
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                switch (field, wire) {
                case (3, .lengthDelimited): // FeedEntity.trip_update
                    feed.tripUpdates.append(parseTripUpdate(try reader.lengthDelimited()))
                case (5, .lengthDelimited): // FeedEntity.alert
                    feed.alerts.append(parseAlert(try reader.lengthDelimited()))
                default:
                    try reader.skip(wire)
                }
            } catch { return } // drop a malformed entity, keep the rest
        }
    }

    private static func parseTripUpdate(_ bytes: [UInt8]) -> RTTripUpdate {
        var update = RTTripUpdate()
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                switch (field, wire) {
                case (1, .lengthDelimited): // TripUpdate.trip
                    var trip = ProtobufReader(try reader.lengthDelimited())
                    while let (f, w) = trip.nextField() {
                        switch (f, w) {
                        case (1, .lengthDelimited): update.tripID = try trip.string()
                        case (5, .lengthDelimited): update.routeID = try trip.string()
                        default: try trip.skip(w)
                        }
                    }
                case (2, .lengthDelimited): // TripUpdate.stop_time_update
                    update.stopTimes.append(parseStopTime(try reader.lengthDelimited()))
                default:
                    try reader.skip(wire)
                }
            } catch { break }
        }
        return update
    }

    private static func parseStopTime(_ bytes: [UInt8]) -> RTStopTime {
        var stopTime = RTStopTime()
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                switch (field, wire) {
                case (2, .lengthDelimited): stopTime.arrival = parseEventTime(try reader.lengthDelimited())
                case (3, .lengthDelimited): stopTime.departure = parseEventTime(try reader.lengthDelimited())
                case (4, .lengthDelimited): stopTime.stopID = try reader.string()
                default: try reader.skip(wire)
                }
            } catch { break }
        }
        return stopTime
    }

    private static func parseEventTime(_ bytes: [UInt8]) -> Int64? {
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                // StopTimeEvent.time = 2 (int64)
                if field == 2, wire == .varint {
                    return Int64(bitPattern: try reader.varint())
                }
                try reader.skip(wire)
            } catch { break }
        }
        return nil
    }

    private static func parseAlert(_ bytes: [UInt8]) -> RTAlert {
        var alert = RTAlert()
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                switch (field, wire) {
                case (1, .lengthDelimited): // Alert.active_period
                    var range = ProtobufReader(try reader.lengthDelimited())
                    var start: Int64?, end: Int64?
                    while let (f, w) = range.nextField() {
                        switch (f, w) {
                        case (1, .varint): start = Int64(bitPattern: try range.varint())
                        case (2, .varint): end = Int64(bitPattern: try range.varint())
                        default: try range.skip(w)
                        }
                    }
                    alert.activePeriods.append((start: start, end: end))
                case (5, .lengthDelimited): // Alert.informed_entity
                    var entity = ProtobufReader(try reader.lengthDelimited())
                    while let (f, w) = entity.nextField() {
                        switch (f, w) {
                        case (2, .lengthDelimited): alert.routeIDs.append(try entity.string())
                        case (5, .lengthDelimited): alert.stopIDs.append(try entity.string())
                        default: try entity.skip(w)
                        }
                    }
                case (10, .lengthDelimited): // Alert.header_text
                    alert.header = parseTranslatedString(try reader.lengthDelimited())
                case (11, .lengthDelimited): // Alert.description_text
                    alert.body = parseTranslatedString(try reader.lengthDelimited())
                default:
                    try reader.skip(wire)
                }
            } catch { break }
        }
        return alert
    }

    private static func parseTranslatedString(_ bytes: [UInt8]) -> String? {
        var reader = ProtobufReader(bytes)
        while let (field, wire) = reader.nextField() {
            do {
                // TranslatedString.translation = 1; take the first.
                if field == 1, wire == .lengthDelimited {
                    var translation = ProtobufReader(try reader.lengthDelimited())
                    while let (f, w) = translation.nextField() {
                        if f == 1, w == .lengthDelimited { return try translation.string() }
                        try translation.skip(w)
                    }
                }
                try reader.skip(wire)
            } catch { break }
        }
        return nil
    }
}
