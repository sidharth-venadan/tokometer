import Foundation

struct UsageLimit: Identifiable, Equatable {
    enum Kind: Hashable {
        case session
        case weekly
        case other(String)
    }

    struct ID: Hashable {
        let kind: Kind
        let scope: String?
    }

    let kind: Kind
    /// The model the limit applies to, such as "Fable".
    let scope: String?
    /// The share of the limit used, from 0 to 1.
    let fraction: Double
    let resetsAt: Date?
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

    /// The share of the window elapsed by `now`: where usage would be at an even pace.
    func pace(at now: Date) -> Double? {
        guard let resetsAt, let window, window > 0, now < resetsAt else { return nil }
        let elapsed = now.timeIntervalSince(resetsAt) + window
        guard elapsed >= 0 else { return nil }
        return min(elapsed / window, 1)
    }
}

extension UsageLimit.Kind {
    static let sessionWindow: TimeInterval = 5 * 3600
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

struct SpendingLimit: Identifiable, Equatable {
    enum Kind: Hashable {
        case allowance
        case extraUsage
    }

    let kind: Kind
    let used: Double
    let limit: Double
    let currencyCode: String
    let resetsAt: Date?

    var id: Kind { kind }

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
    var spending: [SpendingLimit] = []
    let updatedAt: Date?
    var thresholds = UsageThresholds()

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
