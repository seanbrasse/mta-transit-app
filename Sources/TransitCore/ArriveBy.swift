import Foundation

/// The answer to "I need to be there at 6:00 — what do I take?"
public struct ArriveByPlan: Equatable, Sendable {
    public var trip: TripOption
    /// Latest moment to start walking and still board.
    public var leaveBy: Date
    /// Predicted arrival at the destination stop.
    public var arriveAt: Date
    /// Positive = late by this many seconds; negative = early. Zero-or-less
    /// means the target is met.
    public var lateBy: TimeInterval

    public var meetsTarget: Bool { lateBy <= 0 }
}

/// Picks the trip for an arrive-by target, honestly reporting when the best
/// option is still late. Pure function over trip options — real-time trips
/// first, scheduled ones beyond the real-time horizon; the caller merges them.
public struct ArriveByPlanner: Sendable {
    public var walkToStop: TimeInterval
    /// Buffer applied to boarding, mirroring CatchabilityEngine.
    public var buffer: TimeInterval

    public init(walkToStop: TimeInterval, buffer: TimeInterval = 60) {
        self.walkToStop = walkToStop
        self.buffer = buffer
    }

    /// Latest boardable trip that arrives by `target`; when none does, the
    /// earliest-arriving boardable trip with its late-by delta. Nil only
    /// when no trip is boardable at all.
    public func plan(target: Date, options: [TripOption], now: Date) -> ArriveByPlan? {
        let boardable = options.filter { trip in
            now.addingTimeInterval(walkToStop + buffer) <= trip.boardTime
        }
        guard !boardable.isEmpty else { return nil }

        let onTime = boardable
            .filter { $0.arriveTime <= target }
            .max { $0.boardTime < $1.boardTime }
        let best = onTime ?? boardable.min { $0.arriveTime < $1.arriveTime }!

        return ArriveByPlan(
            trip: best,
            leaveBy: best.boardTime.addingTimeInterval(-(walkToStop + buffer)),
            arriveAt: best.arriveTime,
            lateBy: best.arriveTime.timeIntervalSince(target)
        )
    }
}
