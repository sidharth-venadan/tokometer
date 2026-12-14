import Foundation

/// One rate-limit window, such as the 5-hour session or the weekly limit.
struct UsageLimit: Identifiable, Equatable {
    enum Kind: Hashable {
        case session
        case weekly
        /// A limit named by Claude Code's identifier for it, such as "weekly_opus".
        case other(String)
    }

    struct ID: Hashable {
        let kind: Kind
        let scope: String?
    }

    let kind: Kind
    /// The model the limit applies to, such as "Fable", when Claude Code names one.
    let scope: String?
    /// The share of the limit used, from 0 to 1.
    let fraction: Double
    let resetsAt: Date?
    /// How long the window lasts, when known: 5 hours for a session, 7 days for weekly.
    let window: TimeInterval?

    var id: ID { ID(kind: kind, scope: scope) }

    init(
        kind: Kind, scope: String? = nil, fraction: Double, resetsAt: Date?,
        window: TimeInterval? = nil
    ) {
        self.kind = kind
        self.scope = scope
        self.fraction = min(max(fraction, 0), 1)
        self.resetsAt = resetsAt
        self.window = window ?? kind.defaultWindow
    }

    /// How much of the limit would be used by `now` at an even pace, from 0 to 1.
    ///
    /// Claude Code reports only when a window ends, but its length is fixed, so its
    /// start is `resetsAt - window`. `nil` when there's nothing honest to show: no
    /// reset time or length, a reset that's already due, or a clock before the start.
    func pace(at now: Date) -> Double? {
        guard let resetsAt, let window, window > 0, now < resetsAt else { return nil }
        let elapsed = now.timeIntervalSince(resetsAt) + window
        guard elapsed >= 0 else { return nil }
        return min(elapsed / window, 1)
    }
}

extension UsageLimit.Kind {
    static let sessionWindow: TimeInterval = 5 * 3600
    // Flat seconds, not calendar days: `resetsAt` is an absolute time, so this stays
    // right across a daylight saving change.
    static let weeklyWindow: TimeInterval = 7 * 86_400

    fileprivate var defaultWindow: TimeInterval? {
        switch self {
        case .session: Self.sessionWindow
        case .weekly: Self.weeklyWindow
        case .other(let identifier):
            identifier.hasPrefix("weekly") || identifier.hasPrefix("seven_day")
                ? Self.weeklyWindow : nil
        }
    }
}

/// A dollar amount that can run out, such as a credit allowance or extra usage.
struct SpendingLimit: Identifiable, Equatable {
    enum Kind: Hashable {
        /// Credits included with the plan, which renew.
        case allowance
        /// Pay-as-you-go usage beyond the plan's limits, up to a monthly cap.
        case extraUsage
    }

    let kind: Kind
    let used: Double
    let limit: Double
    /// An ISO 4217 code, such as "USD".
    let currencyCode: String
    let resetsAt: Date?

    var id: Kind { kind }

    /// The share spent, from 0 to 1.
    var fraction: Double { limit > 0 ? min(max(used / limit, 0), 1) : 0 }
}

/// The usage levels, from 0 to 1, at which a bar turns orange and then red.
struct UsageThresholds: Equatable {
    var warning = 0.75
    var critical = 0.9
}

struct UsageSnapshot: Equatable {
    /// Session first, then weekly limits.
    let limits: [UsageLimit]
    /// Dollar allowances, shown after the limits. Empty for most plans.
    var spending: [SpendingLimit] = []
    /// When Claude Code last fetched these numbers, if it recorded that.
    let updatedAt: Date?
    var thresholds = UsageThresholds()

    /// The usage of the fullest limit, including per-model limits.
    var highestFraction: Double? {
        limits.map(\.fraction).max()
    }

    /// The next time a window resets, which is when `asOf(_:)` next changes.
    var nextReset: Date? {
        (limits.compactMap(\.resetsAt) + spending.compactMap(\.resetsAt)).min()
    }

    /// This snapshot at `now`, counting windows that have reset since as unused.
    func asOf(_ now: Date) -> UsageSnapshot {
        let limits = limits.map { limit in
            guard let resetsAt = limit.resetsAt, resetsAt <= now else { return limit }
            return UsageLimit(
                kind: limit.kind, scope: limit.scope, fraction: 0, resetsAt: nil,
                window: limit.window)
        }
        let spending = spending.map { item in
            guard let resetsAt = item.resetsAt, resetsAt <= now else { return item }
            return SpendingLimit(
                kind: item.kind, used: 0, limit: item.limit, currencyCode: item.currencyCode,
                resetsAt: nil)
        }
        return UsageSnapshot(
            limits: limits, spending: spending, updatedAt: updatedAt, thresholds: thresholds)
    }
}
