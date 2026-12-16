import Foundation
import Testing

@testable import Tokometer

struct UsageReaderTests {
    let now = Date(timeIntervalSince1970: 1_797_160_000)  // 2026-12-13T11:06:40Z

    @Test func readsTheLimitsList() throws {
        let snapshot = try UsageReader.parse(currentFixture)

        #expect(snapshot.limits.map(\.kind) == [.session, .weekly, .other("weekly_cowork")])
        let expected: [Double] = [17.3 / 100, 15.2 / 100, 40 / 100]
        #expect(snapshot.limits.map(\.fraction) == expected)
        #expect(
            snapshot.limits[0].resetsAt == (try Date("2026-12-13T14:40:00Z", strategy: .iso8601)))
        #expect(snapshot.thresholds == UsageThresholds(warning: 0.7, critical: 0.95))
        #expect(snapshot.updatedAt == Date(timeIntervalSince1970: 1_797_159_765.765))
    }

    @Test func fallsBackToNamedWindows() throws {
        let snapshot = try UsageReader.parse(legacyFixture)

        #expect(snapshot.limits.map(\.kind) == [.session, .weekly, .other("weekly_opus")])
        let expected: [Double] = [88.6 / 100, 11.7 / 100, 95 / 100]
        #expect(snapshot.limits.map(\.fraction) == expected)
        #expect(snapshot.thresholds == UsageThresholds())
    }

    @Test func meterFollowsTheFullestLimit() throws {
        let snapshot = try UsageReader.parse(legacyFixture)

        #expect(snapshot.highestFraction == 0.95)
    }

    @Test func windowThatHasResetCountsAsUnused() throws {
        let snapshot = try UsageReader.parse(legacyFixture)
        #expect(snapshot.nextReset == (try Date("2026-12-13T14:40:00Z", strategy: .iso8601)))

        let afterSessionReset = snapshot.asOf(Date(timeIntervalSince1970: 1_797_180_000))
        #expect(afterSessionReset.limits[0].fraction == 0)
        #expect(afterSessionReset.limits[0].resetsAt == nil)
        #expect(afterSessionReset.limits[1] == snapshot.limits[1])
        #expect(snapshot.asOf(now) == snapshot)
    }

    @Test func toleratesLooseOrOddValues() throws {
        let snapshot = try UsageReader.parse(
            usage(
                #"""
                "five_hour": {"utilization": 42, "resets_at": "2026-12-13T14:40:00Z"},
                "seven_day": {"utilization_precise": 130, "resets_at": "not a date"}
                """#))

        #expect(snapshot.limits.map(\.fraction) == [0.42, 1.0])
        #expect(snapshot.limits[0].resetsAt != nil)
        #expect(snapshot.limits[1].resetsAt == nil)
    }

    @Test func skipsOnlyTheFieldsItCantRead() throws {
        let snapshot = try UsageReader.parse(
            Data(
                #"""
                {"cachedUsageUtilization": {
                  "fetchedAtMs": "yesterday",
                  "utilization": {
                    "limits": [{"kind": 7}, {"kind": "session", "percent": 30}, "odd"],
                    "meter": "loud",
                    "seven_day": {"utilization": "lots"}
                  }
                }}
                """#.utf8))

        #expect(snapshot.limits.map(\.kind) == [.session])
        #expect(snapshot.updatedAt == nil)
        #expect(snapshot.thresholds == UsageThresholds())
    }

    @Test func namesLimitsByTheirModel() throws {
        let snapshot = try UsageReader.parse(
            usage(
                #"""
                "limits": [
                  {"kind": "session", "group": "session", "percent": 10},
                  {"kind": "weekly_scoped", "group": "weekly", "percent": 30,
                   "scope": {"model": {"display_name": "Fable"}}},
                  {"kind": "weekly_scoped", "group": "weekly", "percent": 5,
                   "scope": {"model": {"display_name": "Opus"}}},
                  {"kind": "weekly_odd", "group": 3, "percent": 1, "scope": "everything"}
                ]
                """#))

        #expect(
            snapshot.limits.map(\.title) == [
                "Session", "Weekly · Fable", "Weekly · Opus", "Weekly · Odd",
            ])
        #expect(Set(snapshot.limits.map(\.id)).count == 4)
        let week: TimeInterval = 7 * 86_400
        let windows: [TimeInterval?] = [5 * 3600, week, week, week]
        #expect(snapshot.limits.map(\.window) == windows)
    }

    @Test func readsCreditsAndExtraUsage() throws {
        let snapshot = try UsageReader.parse(
            usage(
                #"""
                "five_hour": {"utilization": 10},
                "iguana_necktie": {"limit_dollars": 250, "used_dollars": 12.5,
                                   "resets_at": "2027-01-01T00:00:00Z"},
                "extra_usage": {"is_enabled": true, "monthly_limit": 5000, "used_credits": 1234,
                                "currency": "EUR", "decimal_places": 2}
                """#))

        #expect(
            snapshot.spending == [
                SpendingLimit(
                    kind: .allowance, used: 12.5, limit: 250, currencyCode: "USD",
                    resetsAt: try Date("2027-01-01T00:00:00Z", strategy: .iso8601)),
                SpendingLimit(
                    kind: .extraUsage, used: 12.34, limit: 50, currencyCode: "EUR", resetsAt: nil),
            ])
        #expect(snapshot.spending[0].fraction == 0.05)
        // An allowance that has renewed counts as unspent, like a limit.
        #expect(snapshot.asOf(Date(timeIntervalSince1970: 1_900_000_000)).spending[0].used == 0)
    }

    @Test func skipsSpendingThePlanDoesntHave() throws {
        #expect(try UsageReader.parse(currentFixture).spending.isEmpty)
        let snapshot = try UsageReader.parse(
            usage(
                #"""
                "five_hour": {"utilization": 10},
                "iguana_necktie": null,
                "extra_usage": {"is_enabled": true, "monthly_limit": null, "used_credits": 3}
                """#))
        #expect(snapshot.spending.isEmpty)
    }

    @Test(arguments: [
        #"{"theme": "dark"}"#,
        "not json",
        #"{"cachedUsageUtilization": {"fetchedAtMs": 1}}"#,
        String(decoding: usage(#""five_hour": null, "seven_day": null"#), as: UTF8.self),
    ])
    func reportsNoUsageWithoutData(json: String) {
        #expect(throws: UsageReaderError.noUsageData) {
            try UsageReader.parse(Data(json.utf8))
        }
    }

    @Test func reportsMissingConfigWhenThereIsNoFile() {
        let reader = UsageReader(url: URL(fileURLWithPath: "/nonexistent/.claude.json"))
        #expect(throws: UsageReaderError.configNotFound) { try reader.read() }
    }

    @Test func reportsAConfigItCantRead() throws {
        let folder = UsageReader(url: URL(fileURLWithPath: NSTemporaryDirectory()))
        #expect(throws: UsageReaderError.configUnreadable) { try folder.read() }

        let locked = try temporaryURL()
        try Data("{}".utf8).write(to: locked)
        defer { try? FileManager.default.removeItem(at: locked) }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        #expect(throws: UsageReaderError.configUnreadable) {
            try UsageReader(url: locked).read()
        }
    }

    @Test func refusesAPipeWithoutBlocking() throws {
        let pipe = try temporaryURL()
        #expect(mkfifo(pipe.path, 0o600) == 0)

        #expect(throws: UsageReaderError.configUnreadable) {
            try UsageReader(url: pipe).read()
        }
    }

    @Test func followsASymlink() throws {
        let file = try temporaryURL()
        try currentFixture.write(to: file)
        let link = try temporaryURL()
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)

        #expect(try UsageReader(url: link).read() != nil)
    }

    @Test func skipsAnUnchangedFile() throws {
        let file = try temporaryURL()
        try legacyFixture.write(to: file)
        let reader = UsageReader(url: file)

        let first = try #require(try reader.read())
        #expect(try reader.read(ifChangedFrom: first.version) == nil)

        try currentFixture.write(to: file)
        let second = try #require(try reader.read(ifChangedFrom: first.version))
        #expect(second.snapshot.limits.count == 3)
    }

    /// Shaped like the cache Claude Code wrote in December 2026, without account data.
    private let currentFixture = usage(
        #"""
        "five_hour": {"utilization": 99, "resets_at": "2026-12-13T14:40:00.286383+00:00"},
        "seven_day_opus": null,
        "extra_usage": {"is_enabled": false},
        "limits": [
          {"kind": "session", "group": "session", "percent": 18, "percent_precise": 17.3,
           "severity": "normal", "resets_at": "2026-12-13T14:40:00.286383+00:00",
           "scope": null, "is_active": true},
          {"kind": "weekly_all", "group": "weekly", "percent": 16, "percent_precise": 15.2,
           "severity": "normal", "resets_at": "2026-12-18T17:00:00.286403+00:00",
           "scope": null, "is_active": false},
          {"kind": "weekly_cowork", "group": "weekly", "percent": 40}
        ],
        "meter": {"show_from": 60, "warning": 70, "critical": 95}
        """#)

    /// The named windows that older Claude Code versions wrote.
    private let legacyFixture = usage(
        #"""
        "five_hour": {
          "utilization": 89,
          "utilization_precise": 88.6,
          "resets_at": "2026-12-13T14:40:00.326442+00:00"
        },
        "seven_day": {
          "utilization": 12,
          "utilization_precise": 11.7,
          "resets_at": "2026-12-18T17:00:00.326459+00:00"
        },
        "seven_day_opus": {"utilization": 95},
        "seven_day_sonnet": null,
        "extra_usage": {"is_enabled": false}
        """#)
}

/// A `~/.claude.json` whose usage cache holds the given utilization entries.
private func usage(_ utilization: String) -> Data {
    Data(
        """
        {
          "theme": "dark",
          "cachedUsageUtilization": {
            "fetchedAtMs": 1797159765765,
            "utilization": { \(utilization) }
          }
        }
        """.utf8)
}

/// A path in a new temporary folder, with nothing at it yet.
private func temporaryURL() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent(".claude.json")
}
