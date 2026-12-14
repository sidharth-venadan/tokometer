import Foundation

enum UsageReaderError: Error {
    case configNotFound
    /// `~/.claude.json` is a symlink, which the App Sandbox won't follow.
    case configIsSymlink
    case noUsageData
}

/// Reads the plan usage that Claude Code caches in `~/.claude.json`.
///
/// Claude Code refreshes this cache while it runs, so reading it needs no
/// credentials and no network access.
struct UsageReader {
    /// One version of the file, so an unchanged file isn't parsed again.
    struct Version: Equatable {
        fileprivate let inode: UInt64
        fileprivate let size: Int64
        fileprivate let modifiedSeconds: Int
        fileprivate let modifiedNanoseconds: Int
    }

    var url = homeDirectory.appendingPathComponent(".claude.json")

    /// Far larger than any real config, so only something that isn't one is refused.
    private static let maxFileSize: off_t = 64 << 20

    /// Reads the usage, or returns `nil` when the file is still at `version`.
    func read(
        ifChangedFrom version: Version? = nil
    ) throws(UsageReaderError) -> (snapshot: UsageSnapshot, version: Version)? {
        // Non-blocking, so a pipe or device at this path can't hang the app.
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            let isSymlink = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?
                .isSymbolicLink
            throw isSymlink == true ? .configIsSymlink : .configNotFound
        }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

        // Check the opened file itself, so it can't be swapped after the check.
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
            info.st_size <= Self.maxFileSize
        else { throw .configNotFound }

        let current = Version(info)
        guard current != version else { return nil }
        let data: Data
        do { data = try file.readToEnd() ?? Data() } catch { throw .configNotFound }
        return (try Self.parse(data), current)
    }

    /// The user's real home folder. In the App Sandbox, `homeDirectoryForCurrentUser`
    /// is the app's container instead.
    private static var homeDirectory: URL {
        guard let path = getpwuid(getuid())?.pointee.pw_dir else {
            return FileManager.default.homeDirectoryForCurrentUser
        }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }

    /// Parses the contents of `~/.claude.json`.
    ///
    /// The format isn't a public API, so anything unexpected in one field
    /// drops only that field.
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
            guard let limit = entry.value, let kind = limit.kind else { return nil }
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

    /// The credit allowance and extra usage, each only when the plan has it.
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

extension UsageReader.Version {
    fileprivate init(_ info: stat) {
        inode = info.st_ino
        size = info.st_size
        modifiedSeconds = info.st_mtimespec.tv_sec
        modifiedNanoseconds = info.st_mtimespec.tv_nsec
    }
}

extension UsageLimit.Kind {
    /// The kind for Claude Code's identifier, such as "session" or "weekly_all".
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
    let cachedUsageUtilization: Cache?
}

private struct Cache: Decodable {
    let fetchedAtMs: Double?
    let utilization: Utilization?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        fetchedAtMs = container.lenient(.fetchedAtMs)
        utilization = container.lenient(.utilization)
    }

    private enum Key: CodingKey { case fetchedAtMs, utilization }
}

private struct Utilization: Decodable {
    let limits: [Lenient<Limit>]?
    let meter: Meter?
    let fiveHour: Window?
    let sevenDay: Window?
    let sevenDayOpus: Window?
    let sevenDaySonnet: Window?
    let iguanaNecktie: Credits?
    let extraUsage: ExtraUsage?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        limits = container.lenient(.limits)
        meter = container.lenient(.meter)
        fiveHour = container.lenient(.fiveHour)
        sevenDay = container.lenient(.sevenDay)
        sevenDayOpus = container.lenient(.sevenDayOpus)
        sevenDaySonnet = container.lenient(.sevenDaySonnet)
        iguanaNecktie = container.lenient(.iguanaNecktie)
        extraUsage = container.lenient(.extraUsage)
    }

    var namedWindows: [(UsageLimit.Kind, Window?)] {
        [
            (.session, fiveHour), (.weekly, sevenDay),
            (.other("weekly_opus"), sevenDayOpus), (.other("weekly_sonnet"), sevenDaySonnet),
        ]
    }

    private enum Key: CodingKey {
        case limits, meter, fiveHour, sevenDay, sevenDayOpus, sevenDaySonnet
        case iguanaNecktie, extraUsage
    }
}

private struct Limit: Decodable {
    let kind: String?
    let group: String?
    let scope: Scope?
    let percent: Double?
    let percentPrecise: Double?
    let resetsAt: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        kind = try container.decodeIfPresent(String.self, forKey: .kind)
        group = container.lenient(.group)
        scope = container.lenient(.scope)
        percent = try container.decodeIfPresent(Double.self, forKey: .percent)
        percentPrecise = try container.decodeIfPresent(Double.self, forKey: .percentPrecise)
        resetsAt = try container.decodeIfPresent(String.self, forKey: .resetsAt)
    }

    private enum Key: CodingKey { case kind, group, scope, percent, percentPrecise, resetsAt }
}

/// What a limit applies to, such as `{"model": {"display_name": "Fable"}}`.
private struct Scope: Decodable {
    let model: Model?

    init(from decoder: any Decoder) throws {
        model = try decoder.container(keyedBy: Key.self).lenient(.model)
    }

    struct Model: Decodable {
        let displayName: String?
    }

    private enum Key: CodingKey { case model }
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

/// A value that decodes to `nil` instead of failing, so one odd entry in a list
/// doesn't drop the rest.
private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}

extension KeyedDecodingContainer {
    fileprivate func lenient<T: Decodable>(_ key: Key) -> T? {
        try? decodeIfPresent(T.self, forKey: key)
    }
}
