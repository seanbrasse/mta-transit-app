import Foundation

/// Catalog of the MTA's GTFS-Realtime endpoints (all keyless):
/// - subway line-group feeds: https://api.mta.info/#/subwayRealTimeFeeds
/// - LIRR / Metro-North feeds
/// - service alerts:          https://api.mta.info/#/serviceAlerts
public enum MTAFeed: String, CaseIterable, Sendable {
    // Subway, by line group.
    case subwayMain = "nyct%2Fgtfs"        // 1 2 3 4 5 6 7 S
    case subwayACE = "nyct%2Fgtfs-ace"     // A C E, Rockaway & Franklin shuttles
    case subwayBDFM = "nyct%2Fgtfs-bdfm"
    case subwayG = "nyct%2Fgtfs-g"
    case subwayJZ = "nyct%2Fgtfs-jz"
    case subwayNQRW = "nyct%2Fgtfs-nqrw"
    case subwayL = "nyct%2Fgtfs-l"
    case statenIsland = "nyct%2Fgtfs-si"

    // Commuter rail.
    case lirr = "lirr%2Fgtfs-lirr"
    case metroNorth = "mnr%2Fgtfs-mnr"

    // Service alerts (GTFS-RT alert entities).
    case allAlerts = "camsys%2Fall-alerts"
    case subwayAlerts = "camsys%2Fsubway-alerts"
    case busAlerts = "camsys%2Fbus-alerts"
    case lirrAlerts = "camsys%2Flirr-alerts"
    case mnrAlerts = "camsys%2Fmnr-alerts"

    public static let baseURL = "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/"

    public var url: URL {
        // rawValue is pre-encoded ("%2F"); build from string, not components.
        URL(string: Self.baseURL + rawValue)!
    }

    /// The realtime feed carrying a given route. Subway routes are the GTFS
    /// route IDs riders know ("A", "6", "GS"...); "LIRR"/"MNR" select the
    /// railroads.
    public static func feed(forRoute route: String) -> MTAFeed? {
        switch route.uppercased() {
        case "1", "2", "3", "4", "5", "6", "6X", "7", "7X", "S", "GS":
            return .subwayMain
        case "A", "C", "E", "H", "FS", "SF", "SR":
            return .subwayACE
        case "B", "D", "F", "FX", "M":
            return .subwayBDFM
        case "G":
            return .subwayG
        case "J", "Z":
            return .subwayJZ
        case "N", "Q", "R", "W":
            return .subwayNQRW
        case "L":
            return .subwayL
        case "SI", "SIR":
            return .statenIsland
        case "LIRR":
            return .lirr
        case "MNR", "METRO-NORTH", "METRO NORTH":
            return .metroNorth
        default:
            return nil
        }
    }
}
