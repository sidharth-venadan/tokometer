import Foundation

/// One rate-limit window, such as the 5-hour session or the weekly limit.
struct UsageLimit: Identifiable, Equatable {
    enum Kind: Hashable {
        case session
        case weekly
        /// A limit named by Claude Code's identifier for it, such as "weekly_opus".
        case other(String)
    }

    let kind: Kind
    /// The share of the limit used, from 0 to 1.
    let fraction: Double
    let resetsAt: Date?

    var id: Kind { kind }

    init(kind: Kind, fraction: Double, resetsAt: Date?) {
        self.kind = kind
        self.fraction = min(max(fraction, 0), 1)
        self.resetsAt = resetsAt
    }
}

/// The usage levels, from 0 to 1, at which a bar turns orange and then red.
struct UsageThresholds: Equatable {
    var warning = 0.75
    var critical = 0.9
}

struct UsageSnapshot: Equatable {
    /// Session first, then weekly limits.
    let limits: [UsageLimit]
    /// When Claude Code last fetched these numbers, if it recorded that.
    let updatedAt: Date?
    var thresholds = UsageThresholds()

    /// The usage of the fullest limit, including per-model limits.
    var highestFraction: Double? {
        limits.map(\.fraction).max()
    }

    /// The next time a window resets, which is when `asOf(_:)` next changes.
    var nextReset: Date? {
        limits.compactMap(\.resetsAt).min()
    }

    /// This snapshot at `now`, counting windows that have reset since as unused.
    func asOf(_ now: Date) -> UsageSnapshot {
        let limits = limits.map { limit in
            guard let resetsAt = limit.resetsAt, resetsAt <= now else { return limit }
            return UsageLimit(kind: limit.kind, fraction: 0, resetsAt: nil)
        }
        return UsageSnapshot(limits: limits, updatedAt: updatedAt, thresholds: thresholds)
    }
}
