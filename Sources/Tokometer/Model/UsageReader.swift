import Foundation

enum UsageReaderError: Error {
    case configNotFound
    /// The file is there but can't be opened, or is too large.
    case configUnreadable
    case noUsageData
}

struct UsageReader {
    var url = Home.directory.appendingPathComponent(".claude.json")

    private static let maxFileSize = 64 << 20

    func read() throws(UsageReaderError) -> UsageSnapshot {
        let file: RegularFile
        do {
            file = try RegularFile(path: url.path)
        } catch {
            throw error == .missing ? .configNotFound : .configUnreadable
        }
        guard let data = file.read(limit: Self.maxFileSize) else { throw .configUnreadable }
        return try Self.parse(data)
    }

    /// The format isn't a public API, so anything unexpected in one field drops only that field.
    static func parse(_ data: Data) throws(UsageReaderError) -> UsageSnapshot {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        guard
            let config = try? decoder.decode(ClaudeConfig.self, from: data),
            let cache = config.cachedUsageUtilization,
            let utilization = cache.utilization
        else {
            throw .noUsageData
        }

        // Prefer the general list of limits, then the named windows it replaces.
        let listed = (utilization.limits ?? []).compactMap { entry -> UsageLimit? in
            guard let limit = entry.wrappedValue, let kind = limit.kind else { return nil }
            return usageLimit(
                UsageLimit.Kind(kind), scope: limit.scope?.model?.displayName,
                percent: limit.percentPrecise ?? limit.percent, resetsAt: limit.resetsAt,
                window: limit.group.flatMap(window(forGroup:)))
        }
        let limits =
            listed.isEmpty
            ? utilization.namedWindows.compactMap { kind, window in
                window.flatMap {
                    usageLimit(
                        kind, percent: $0.utilizationPrecise ?? $0.utilization,
                        resetsAt: $0.resetsAt)
                }
            } : listed
        guard !limits.isEmpty else { throw .noUsageData }

        var thresholds = UsageThresholds()
        if let warning = utilization.meter?.warning { thresholds.warning = warning / 100 }
        if let critical = utilization.meter?.critical { thresholds.critical = critical / 100 }

        return UsageSnapshot(
            limits: limits,
            spending: spending(in: utilization),
            updatedAt: cache.fetchedAtMs.map { Date(timeIntervalSince1970: $0 / 1000) },
            thresholds: thresholds)
    }

    private static func usageLimit(
        _ kind: UsageLimit.Kind, scope: String? = nil, percent: Double?, resetsAt: String?,
        window: TimeInterval? = nil
    ) -> UsageLimit? {
        guard let percent else { return nil }
        let scope = scope?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UsageLimit(
            kind: kind, scope: scope?.isEmpty == false ? scope : nil, fraction: percent / 100,
            resetsAt: resetsAt.flatMap(parseDate), window: window)
    }

    private static func window(forGroup group: String) -> TimeInterval? {
        switch group {
        case "session": UsageLimit.Kind.sessionWindow
        case "weekly": UsageLimit.Kind.weeklyWindow
        default: nil
        }
    }

    private static func spending(in utilization: Utilization) -> [SpendingLimit] {
        var spending: [SpendingLimit] = []
        // Named `iguana_necktie` in the cache, in whole dollars.
        if let credits = utilization.iguanaNecktie, let limit = credits.limitDollars, limit > 0 {
            spending.append(
                SpendingLimit(
                    kind: .allowance, used: credits.usedDollars ?? 0, limit: limit,
                    currencyCode: "USD", resetsAt: credits.resetsAt.flatMap(parseDate)))
        }
        // In minor units, such as cents.
        if let extra = utilization.extraUsage, extra.isEnabled == true,
            let limit = extra.monthlyLimit, limit > 0
        {
            let places = min(max(extra.decimalPlaces ?? 2, 0), 6)
            let scale = pow(10, Double(places))
            spending.append(
                SpendingLimit(
                    kind: .extraUsage, used: (extra.usedCredits ?? 0) / scale,
                    limit: limit / scale, currencyCode: extra.currency ?? "USD", resetsAt: nil))
        }
        return spending
    }

    /// Parses ISO 8601 timestamps with any number of fractional-second digits.
    private static func parseDate(_ string: String) -> Date? {
        let withoutFraction = string.replacingOccurrences(
            of: #"\.\d+"#, with: "", options: .regularExpression
        )
        return try? Date(withoutFraction, strategy: .iso8601)
    }
}

extension UsageLimit.Kind {
    fileprivate init(_ identifier: String) {
        switch identifier {
        case "session": self = .session
        case "weekly_all": self = .weekly
        default: self = .other(identifier)
        }
    }
}

// MARK: - Cache format

private struct ClaudeConfig: Decodable {
    @Lenient var cachedUsageUtilization: Cache?
}

private struct Cache: Decodable {
    @Lenient var fetchedAtMs: Double?
    @Lenient var utilization: Utilization?
}

private struct Utilization: Decodable {
    @Lenient var limits: [Lenient<Limit>]?
    @Lenient var meter: Meter?
    @Lenient var fiveHour: Window?
    @Lenient var sevenDay: Window?
    @Lenient var sevenDayOpus: Window?
    @Lenient var sevenDaySonnet: Window?
    @Lenient var iguanaNecktie: Credits?
    @Lenient var extraUsage: ExtraUsage?

    var namedWindows: [(UsageLimit.Kind, Window?)] {
        [
            (.session, fiveHour), (.weekly, sevenDay),
            (.other("weekly_opus"), sevenDayOpus), (.other("weekly_sonnet"), sevenDaySonnet),
        ]
    }
}

private struct Limit: Decodable {
    @Lenient var kind: String?
    @Lenient var group: String?
    @Lenient var scope: Scope?
    @Lenient var percent: Double?
    @Lenient var percentPrecise: Double?
    @Lenient var resetsAt: String?
}

/// What a limit applies to, such as `{"model": {"display_name": "Fable"}}`.
private struct Scope: Decodable {
    struct Model: Decodable {
        let displayName: String?
    }

    @Lenient var model: Model?
}

private struct Credits: Decodable {
    let limitDollars: Double?
    let usedDollars: Double?
    let resetsAt: String?
}

private struct ExtraUsage: Decodable {
    let isEnabled: Bool?
    let monthlyLimit: Double?
    let usedCredits: Double?
    let currency: String?
    let decimalPlaces: Int?
}

private struct Meter: Decodable {
    let warning: Double?
    let critical: Double?
}

private struct Window: Decodable {
    let utilization: Double?
    let utilizationPrecise: Double?
    let resetsAt: String?
}
