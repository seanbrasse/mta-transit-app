import Foundation

/// Tiny protobuf wire-format *encoder* for building binary GTFS-RT fixtures
/// in tests without protoc. Mirrors the field numbers the decoder pins.
enum Proto {
    static func varint(_ value: UInt64) -> [UInt8] {
        var v = value
        var out: [UInt8] = []
        repeat {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            out.append(byte)
        } while v != 0
        return out
    }

    static func key(_ field: Int, _ wire: Int) -> [UInt8] {
        varint(UInt64(field << 3 | wire))
    }

    static func varintField(_ field: Int, _ value: Int64) -> [UInt8] {
        key(field, 0) + varint(UInt64(bitPattern: value))
    }

    static func bytesField(_ field: Int, _ payload: [UInt8]) -> [UInt8] {
        key(field, 2) + varint(UInt64(payload.count)) + payload
    }

    static func stringField(_ field: Int, _ value: String) -> [UInt8] {
        bytesField(field, Array(value.utf8))
    }
}

/// Builders for the GTFS-RT messages the app decodes.
enum RTFixture {
    static func stopTimeEvent(time: Int64) -> [UInt8] {
        Proto.varintField(2, time) // StopTimeEvent.time
    }

    static func stopTimeUpdate(stopID: String, arrival: Int64? = nil, departure: Int64? = nil) -> [UInt8] {
        var out: [UInt8] = []
        if let arrival { out += Proto.bytesField(2, stopTimeEvent(time: arrival)) }
        if let departure { out += Proto.bytesField(3, stopTimeEvent(time: departure)) }
        out += Proto.stringField(4, stopID)
        return out
    }

    static func tripUpdate(tripID: String, routeID: String, stops: [[UInt8]]) -> [UInt8] {
        let trip = Proto.stringField(1, tripID) + Proto.stringField(5, routeID)
        return Proto.bytesField(1, trip) + stops.flatMap { Proto.bytesField(2, $0) }
    }

    static func translated(_ text: String) -> [UInt8] {
        Proto.bytesField(1, Proto.stringField(1, text) + Proto.stringField(2, "en"))
    }

    static func alert(
        header: String,
        body: String? = nil,
        routeIDs: [String] = [],
        periods: [(Int64?, Int64?)] = []
    ) -> [UInt8] {
        var out: [UInt8] = []
        for (start, end) in periods {
            var range: [UInt8] = []
            if let start { range += Proto.varintField(1, start) }
            if let end { range += Proto.varintField(2, end) }
            out += Proto.bytesField(1, range)
        }
        for route in routeIDs {
            out += Proto.bytesField(5, Proto.stringField(2, route)) // EntitySelector.route_id
        }
        out += Proto.bytesField(10, translated(header))
        if let body { out += Proto.bytesField(11, translated(body)) }
        return out
    }

    /// FeedMessage from entities; each entity wraps a trip_update (3) or alert (5).
    static func feed(tripUpdates: [[UInt8]] = [], alerts: [[UInt8]] = []) -> Data {
        var out: [UInt8] = []
        // FeedHeader (field 1) with version "2.0" — decoder must skip it.
        out += Proto.bytesField(1, Proto.stringField(1, "2.0"))
        var counter = 0
        for update in tripUpdates {
            counter += 1
            out += Proto.bytesField(2, Proto.stringField(1, "\(counter)") + Proto.bytesField(3, update))
        }
        for alert in alerts {
            counter += 1
            out += Proto.bytesField(2, Proto.stringField(1, "\(counter)") + Proto.bytesField(5, alert))
        }
        return Data(out)
    }
}
