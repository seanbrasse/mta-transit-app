import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Minimal transport seam so clients are testable without a network.
public protocol HTTPGetting: Sendable {
    func get(_ url: URL) async throws -> Data
}

/// Client for the MTA Bus Time SIRI StopMonitoring API — the programmatic
/// equivalent of texting a stop code to 511123, using the same stop codes.
/// Key registration: https://register.developer.obanyc.com/
public struct BusTimeClient: Sendable {
    public enum ClientError: Error, Equatable {
        case badURL
    }

    public var apiKey: String
    public var transport: any HTTPGetting
    public var baseURL: String

    public init(
        apiKey: String,
        transport: any HTTPGetting,
        baseURL: String = "https://bustime.mta.info/api/siri/stop-monitoring.json"
    ) {
        self.apiKey = apiKey
        self.transport = transport
        self.baseURL = baseURL
    }

    func url(stopCode: String, route: String?) throws -> URL {
        guard var components = URLComponents(string: baseURL) else { throw ClientError.badURL }
        var items = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "version", value: "2"),
            URLQueryItem(name: "OperatorRef", value: "MTA"),
            URLQueryItem(name: "MonitoringRef", value: stopCode),
        ]
        if let route {
            // Feed line refs are agency-prefixed, e.g. "MTA NYCT_B63".
            let ref = route.contains("_") ? route : "MTA NYCT_\(route)"
            items.append(URLQueryItem(name: "LineRef", value: ref))
        }
        components.queryItems = items
        guard let url = components.url else { throw ClientError.badURL }
        return url
    }

    /// Next arrivals at a stop, soonest first. `stopCode` is the 6-digit
    /// code from the bus stop sign; `route` optionally filters (e.g. "B63").
    public func arrivals(stopCode: String, route: String? = nil) async throws -> [Arrival] {
        let data = try await transport.get(try url(stopCode: stopCode, route: route))
        return try SiriStopMonitoring.arrivals(fromJSON: data, stopID: stopCode)
    }
}

/// Default URLSession-backed transport for app targets.
public struct URLSessionTransport: HTTPGetting {
    public init() {}
    public func get(_ url: URL) async throws -> Data {
        #if canImport(FoundationNetworking)
        // Linux URLSession lacks the async API; wrap the callback form.
        return try await withCheckedThrowingContinuation { continuation in
            URLSession.shared.dataTask(with: url) { data, _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: data ?? Data()) }
            }.resume()
        }
        #else
        let (data, _) = try await URLSession.shared.data(from: url)
        return data
        #endif
    }
}
