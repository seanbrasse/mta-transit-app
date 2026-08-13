import Foundation

/// Fare category a ride falls into. Amounts live in `FareSchedule` (all
/// configurable — fare hikes are data, not code); commuter rail is priced
/// per saved route because LIRR/MNR fares are zone- and peak-dependent.
public enum FareClass: String, Codable, Sendable, CaseIterable {
    /// Subway, local/limited/SBS bus — one flat fare, OMNY-capped.
    case subwayLocalBus
    /// Express bus — higher flat fare, counts toward the higher OMNY cap.
    case expressBus
    /// LIRR / Metro-North — priced per ride via `Ride.customFareCents`.
    case commuterRail
}

/// One logged ride. The user tells us they rode; we do the math.
public struct Ride: Equatable, Sendable, Codable {
    public var date: Date
    public var fareClass: FareClass
    /// Route label for display/per-route breakdown, e.g. "B63", "F", "LIRR Babylon".
    public var route: String
    public var mode: TransitMode
    /// Required for `.commuterRail` (zone fares); overrides the schedule
    /// for other classes when set (e.g. reduced fare).
    public var customFareCents: Int?

    public init(date: Date, fareClass: FareClass, route: String, mode: TransitMode, customFareCents: Int? = nil) {
        self.date = date
        self.fareClass = fareClass
        self.route = route
        self.mode = mode
        self.customFareCents = customFareCents
    }
}

/// Current MTA fares in integer cents. Defaults are the January 4, 2026
/// values; verify against https://www.mta.info/fares-tolls when they change.
public struct FareSchedule: Equatable, Sendable, Codable {
    public var subwayLocalBusCents: Int
    public var expressBusCents: Int
    /// OMNY rolling 7-day cap when only subway/local bus rides are involved.
    public var weeklyCapCents: Int
    /// OMNY rolling 7-day cap once express bus rides are in the window.
    public var weeklyCapWithExpressCents: Int
    /// Free transfer window (bus↔subway, bus↔bus), seconds.
    public var transferWindow: TimeInterval

    public init(
        subwayLocalBusCents: Int = 300,
        expressBusCents: Int = 725,
        weeklyCapCents: Int = 3500,
        weeklyCapWithExpressCents: Int = 6700,
        transferWindow: TimeInterval = 2 * 60 * 60
    ) {
        self.subwayLocalBusCents = subwayLocalBusCents
        self.expressBusCents = expressBusCents
        self.weeklyCapCents = weeklyCapCents
        self.weeklyCapWithExpressCents = weeklyCapWithExpressCents
        self.transferWindow = transferWindow
    }

    public func baseFareCents(for ride: Ride) -> Int {
        if let custom = ride.customFareCents { return custom }
        switch ride.fareClass {
        case .subwayLocalBus: return subwayLocalBusCents
        case .expressBus: return expressBusCents
        case .commuterRail: return 0 // must come from customFareCents
        }
    }
}

/// Why a ride was charged what it was charged.
public enum ChargeReason: String, Equatable, Sendable {
    case fullFare
    case freeTransfer
    case capped
    case partiallyCapped
}

public struct ChargedRide: Equatable, Sendable {
    public var ride: Ride
    public var chargedCents: Int
    public var reason: ChargeReason
}

/// Applies MTA charging rules to a ride log, in order:
/// 1. Free transfer: bus↔subway or bus↔bus within the transfer window of the
///    last *paid* ride (one transfer per paid fare; subway→subway excluded).
/// 2. OMNY rolling 7-day cap over capped classes (subway/local + express).
/// This mirrors OMNY behavior closely enough for personal budgeting; it is
/// not a fare authority.
public struct FareEngine: Sendable {
    public var schedule: FareSchedule

    public init(schedule: FareSchedule = FareSchedule()) {
        self.schedule = schedule
    }

    static func transferEligible(from prior: Ride, to next: Ride) -> Bool {
        // One leg must be a bus; two subway swipes are separate fares.
        guard prior.fareClass == .subwayLocalBus || prior.fareClass == .expressBus,
              next.fareClass == .subwayLocalBus else { return false }
        return prior.mode == .bus || next.mode == .bus
    }

    public func charge(_ rides: [Ride]) -> [ChargedRide] {
        let ordered = rides.sorted { $0.date < $1.date }
        var results: [ChargedRide] = []
        // The paid ride a free transfer could hang off, if not yet used.
        var openTransfer: Ride?

        for ride in ordered {
            let base = schedule.baseFareCents(for: ride)

            // Commuter rail: outside transfers and the cap entirely.
            if ride.fareClass == .commuterRail {
                results.append(ChargedRide(ride: ride, chargedCents: base, reason: .fullFare))
                continue
            }

            if let prior = openTransfer,
               ride.date.timeIntervalSince(prior.date) <= schedule.transferWindow,
               Self.transferEligible(from: prior, to: ride) {
                results.append(ChargedRide(ride: ride, chargedCents: 0, reason: .freeTransfer))
                openTransfer = nil // one free transfer per paid fare
                continue
            }

            // OMNY cap: total charged for capped rides in the trailing 7 days.
            let windowStart = ride.date.addingTimeInterval(-7 * 24 * 60 * 60)
            let windowCharges = results
                .filter { $0.ride.fareClass != .commuterRail }
                .filter { $0.ride.date > windowStart && $0.ride.date <= ride.date }
            let spent = windowCharges.reduce(0) { $0 + $1.chargedCents }
            let expressInWindow = ride.fareClass == .expressBus
                || windowCharges.contains { $0.ride.fareClass == .expressBus }
            let cap = expressInWindow ? schedule.weeklyCapWithExpressCents : schedule.weeklyCapCents

            let charged = max(0, min(base, cap - spent))
            let reason: ChargeReason =
                if charged == 0 { .capped }
                else if charged < base { .partiallyCapped }
                else { .fullFare }
            results.append(ChargedRide(ride: ride, chargedCents: charged, reason: reason))
            if charged > 0 { openTransfer = ride }
        }
        return results
    }
}

/// Daily / weekly / monthly rollups of charged rides, plus a per-route
/// breakdown — "total up my costs, given I tell you I rode."
public struct CostReport: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func totalCents(_ charges: [ChargedRide], onDay day: Date) -> Int {
        charges
            .filter { calendar.isDate($0.ride.date, inSameDayAs: day) }
            .reduce(0) { $0 + $1.chargedCents }
    }

    /// Calendar week (per `calendar.firstWeekday`) containing `date`.
    public func totalCents(_ charges: [ChargedRide], inWeekOf date: Date) -> Int {
        charges
            .filter { calendar.isDate($0.ride.date, equalTo: date, toGranularity: .weekOfYear) }
            .reduce(0) { $0 + $1.chargedCents }
    }

    public func totalCents(_ charges: [ChargedRide], inMonthOf date: Date) -> Int {
        charges
            .filter { calendar.isDate($0.ride.date, equalTo: date, toGranularity: .month) }
            .reduce(0) { $0 + $1.chargedCents }
    }

    /// Total charged per route label, descending by spend.
    public func byRoute(_ charges: [ChargedRide]) -> [(route: String, cents: Int)] {
        Dictionary(grouping: charges, by: { $0.ride.route })
            .map { (route: $0.key, cents: $0.value.reduce(0) { $0 + $1.chargedCents }) }
            .sorted { $0.cents > $1.cents }
    }
}
