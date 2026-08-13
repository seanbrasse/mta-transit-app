import Foundation

/// Whether the rider can reach the stop before a given arrival.
public enum Catchability: String, Equatable, Sendable {
    /// Walk ETA + buffer comfortably beats the arrival.
    case makeable
    /// Reachable only if they leave immediately; inside the buffer.
    case tight
    /// The vehicle will be gone before they can get there.
    case missed
}

public struct LabeledArrival: Equatable, Sendable {
    public var arrival: Arrival
    public var label: Catchability
    /// Slack between reaching the stop and the vehicle arriving. Negative
    /// means the rider gets there after the vehicle.
    public var slack: TimeInterval
}

/// Pure "can I make it?" math: compares walking ETA against predicted
/// arrivals. Rounds toward pessimism — a wrong "you'll make it" costs the
/// rider a missed bus; a wrong "tight" costs nothing.
public struct CatchabilityEngine: Sendable {
    /// Extra safety margin on top of the walk ETA (default 60s).
    public var buffer: TimeInterval
    /// Fixed extra seconds to reach the platform once at the location —
    /// e.g. subway fare gates and stairs MapKit can't see.
    public var accessTime: TimeInterval

    public init(buffer: TimeInterval = 60, accessTime: TimeInterval = 0) {
        self.buffer = buffer
        self.accessTime = accessTime
    }

    public func label(_ arrivals: [Arrival], walkETA: TimeInterval, now: Date) -> [LabeledArrival] {
        arrivals.map { arrival in
            let reach = now.addingTimeInterval(walkETA + accessTime)
            let slack = arrival.expected.timeIntervalSince(reach)
            let label: Catchability =
                if slack >= buffer { .makeable }
                else if slack >= 0 { .tight }
                else { .missed }
            return LabeledArrival(arrival: arrival, label: label, slack: slack)
        }
    }

    /// The first arrival the rider can still catch (tight counts — it's
    /// catchable if they leave right now), or nil if everything shown is gone.
    public func firstCatchable(_ arrivals: [Arrival], walkETA: TimeInterval, now: Date) -> LabeledArrival? {
        label(arrivals, walkETA: walkETA, now: now)
            .first { $0.label != .missed }
    }
}
