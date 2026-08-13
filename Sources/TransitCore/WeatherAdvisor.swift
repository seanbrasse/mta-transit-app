import Foundation

/// A point-in-time forecast sample at the stop's coordinates. The app fills
/// these from WeatherKit (minute/hourly) or the NWS hourly forecast.
public struct ForecastSample: Equatable, Sendable {
    public var time: Date
    /// 0...1 chance of precipitation around this time.
    public var precipitationChance: Double
    /// Apparent temperature in °F ("feels like").
    public var feelsLikeF: Double

    public init(time: Date, precipitationChance: Double, feelsLikeF: Double) {
        self.time = time
        self.precipitationChance = precipitationChance
        self.feelsLikeF = feelsLikeF
    }
}

/// How weather should shape the wait.
public enum WaitComfort: String, Equatable, Sendable {
    /// Nothing notable — pad the departure generously.
    case normal
    /// Hot enough that minutes at the stop are the cost to minimize.
    case minimizeHeat
    /// Cold enough that minutes at the stop are the cost to minimize.
    case minimizeCold
}

public struct WeatherAdvice: Equatable, Sendable {
    public var umbrella: Bool
    public var comfort: WaitComfort
    /// Worst precipitation chance seen inside the trip window, for display.
    public var peakPrecipitationChance: Double
}

/// Pure weather → advice mapping over the rider's walk + wait window.
/// Unit-testable with canned forecasts; no weather SDK types leak in here.
public struct WeatherAdvisor: Sendable {
    public var umbrellaThreshold: Double
    public var hotFeelsLikeF: Double
    public var coldFeelsLikeF: Double

    public init(umbrellaThreshold: Double = 0.3, hotFeelsLikeF: Double = 85, coldFeelsLikeF: Double = 25) {
        self.umbrellaThreshold = umbrellaThreshold
        self.hotFeelsLikeF = hotFeelsLikeF
        self.coldFeelsLikeF = coldFeelsLikeF
    }

    /// `window` is walk start → predicted board time.
    public func advice(samples: [ForecastSample], window: ClosedRange<Date>) -> WeatherAdvice {
        let relevant = samples.filter { window.contains($0.time) }
        guard !relevant.isEmpty else {
            return WeatherAdvice(umbrella: false, comfort: .normal, peakPrecipitationChance: 0)
        }
        let peakPrecip = relevant.map(\.precipitationChance).max() ?? 0
        let peakFeels = relevant.map(\.feelsLikeF).max() ?? 0
        let minFeels = relevant.map(\.feelsLikeF).min() ?? 0

        // Heat wins ties: baking at the stop is the complaint this exists for.
        let comfort: WaitComfort =
            if peakFeels >= hotFeelsLikeF { .minimizeHeat }
            else if minFeels <= coldFeelsLikeF { .minimizeCold }
            else { .normal }

        return WeatherAdvice(
            umbrella: peakPrecip >= umbrellaThreshold,
            comfort: comfort,
            peakPrecipitationChance: peakPrecip
        )
    }
}

/// Turns weather comfort into a departure recommendation: normally aim to be
/// at the stop early; in punishing weather, as late as safely possible.
public struct DepartureAdvisor: Sendable {
    /// Comfortable at-stop margin in normal weather.
    public var normalMargin: TimeInterval
    /// Minimum margin we never shave below, whatever the weather.
    public var shortestSafeMargin: TimeInterval

    public init(normalMargin: TimeInterval = 300, shortestSafeMargin: TimeInterval = 120) {
        self.normalMargin = normalMargin
        self.shortestSafeMargin = shortestSafeMargin
    }

    /// When to start walking for `arrival`, given the walk and the weather.
    public func leaveTime(for arrival: Arrival, walkETA: TimeInterval, comfort: WaitComfort) -> Date {
        let margin = comfort == .normal ? normalMargin : shortestSafeMargin
        return arrival.expected.addingTimeInterval(-(walkETA + margin))
    }

    /// Expected minutes standing at the stop if the rider leaves at
    /// `leaveTime` and the vehicle is on prediction.
    public func expectedWait(for arrival: Arrival, walkETA: TimeInterval, leaving leave: Date) -> TimeInterval {
        arrival.expected.timeIntervalSince(leave.addingTimeInterval(walkETA))
    }
}
