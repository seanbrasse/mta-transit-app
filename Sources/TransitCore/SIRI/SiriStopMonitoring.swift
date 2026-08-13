import Foundation

/// Codable mirror of the MTA Bus Time SIRI StopMonitoring JSON response.
/// The shape is deep and every field is optional in practice, so everything
/// here is optional and the mapping to `Arrival` is defensive.
///
/// Reference: https://bustime.mta.info/wiki/Developers/SIRIStopMonitoring
public enum Siri {
    public struct Envelope: Decodable, Sendable {
        public var Siri: ServiceDeliveryContainer?
    }

    public struct ServiceDeliveryContainer: Decodable, Sendable {
        public var ServiceDelivery: ServiceDelivery?
    }

    public struct ServiceDelivery: Decodable, Sendable {
        public var ResponseTimestamp: String?
        public var StopMonitoringDelivery: [StopMonitoringDelivery]?
    }

    public struct StopMonitoringDelivery: Decodable, Sendable {
        public var MonitoredStopVisit: [MonitoredStopVisit]?
        public var ValidUntil: String?
    }

    public struct MonitoredStopVisit: Decodable, Sendable {
        public var MonitoredVehicleJourney: MonitoredVehicleJourney?
        public var RecordedAtTime: String?
    }

    public struct MonitoredVehicleJourney: Decodable, Sendable {
        public var LineRef: String?
        public var PublishedLineName: String?
        public var DestinationName: String?
        public var VehicleRef: String?
        public var MonitoredCall: MonitoredCall?
    }

    public struct MonitoredCall: Decodable, Sendable {
        public var ExpectedArrivalTime: String?
        public var ExpectedDepartureTime: String?
        public var StopPointRef: String?
        public var Extensions: Extensions?
    }

    public struct Extensions: Decodable, Sendable {
        public var Distances: Distances?
    }

    /// MTA's SIRI extension carrying rider-facing progress information.
    public struct Distances: Decodable, Sendable {
        public var PresentableDistance: String?
        public var DistanceFromCall: Double?
        public var StopsFromCall: Int?
        public var CallDistanceAlongRoute: Double?
    }
}

public enum SiriDecodingError: Error, Equatable {
    case malformedResponse
}

public enum SiriStopMonitoring {
    /// SIRI timestamps look like `2026-08-13T12:06:30.000-04:00`.
    nonisolated(unsafe) private static let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let dateFormatterNoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseDate(_ s: String?) -> Date? {
        guard let s else { return nil }
        return dateFormatter.date(from: s) ?? dateFormatterNoFraction.date(from: s)
    }

    /// Decode a StopMonitoring JSON payload into arrivals for `stopID`,
    /// sorted soonest-first. Visits without a usable time are dropped —
    /// showing a bus with no time is worse than not showing it.
    public static func arrivals(fromJSON data: Data, stopID: String) throws -> [Arrival] {
        let envelope: Siri.Envelope
        do {
            envelope = try JSONDecoder().decode(Siri.Envelope.self, from: data)
        } catch {
            throw SiriDecodingError.malformedResponse
        }
        let visits = envelope.Siri?.ServiceDelivery?.StopMonitoringDelivery?
            .compactMap(\.MonitoredStopVisit)
            .flatMap(\.self) ?? []

        return visits.compactMap { visit -> Arrival? in
            guard let journey = visit.MonitoredVehicleJourney else { return nil }
            let call = journey.MonitoredCall
            guard let expected = parseDate(call?.ExpectedArrivalTime)
                ?? parseDate(call?.ExpectedDepartureTime) else { return nil }
            // "MTA NYCT_B63" -> "B63" when PublishedLineName is missing.
            let route = journey.PublishedLineName
                ?? journey.LineRef?.split(separator: "_").last.map(String.init)
                ?? "?"
            return Arrival(
                route: route,
                destination: journey.DestinationName,
                stopID: call?.StopPointRef?.replacingOccurrences(of: "MTA_", with: "") ?? stopID,
                expected: expected,
                stopsAway: call?.Extensions?.Distances?.StopsFromCall,
                distanceText: call?.Extensions?.Distances?.PresentableDistance,
                vehicleRef: journey.VehicleRef,
                mode: .bus
            )
        }
        .sorted { $0.expected < $1.expected }
    }
}
