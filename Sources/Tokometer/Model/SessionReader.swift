import Darwin
import Foundation

/// Never opens the `.key` files beside the session files, which hold tokens.
struct SessionReader: Sendable {
    var directory = Home.directory.appendingPathComponent(".claude/sessions")
    var isRunning: @Sendable (pid_t, Date?) -> Bool = ProcessCheck.isRunning

    private static let maxFileSize = 1 << 20

    func read() -> [ClaudeSession] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)) ?? []
        let sessions = files.compactMap { url -> ClaudeSession? in
            guard url.pathExtension == "json",
                let file = try? RegularFile(path: url.path, followsLinks: false),
                let data = file.read(limit: Self.maxFileSize),
                let (session, processStart) = Self.parse(data),
                // Skips the app's own `claude -p /usage` runs.
                !KernelProcess.ancestors(of: session.pid).contains(getpid()),
                isRunning(session.pid, processStart)
            else { return nil }
            return session
        }
        return Self.sorted(sessions)
    }

    /// Unreadable fields are dropped, but a file without a process ID isn't a session.
    static func parse(_ data: Data) -> (ClaudeSession, processStart: Date?)? {
        let decoder = JSONDecoder()
        guard let file = try? decoder.decode(SessionFile.self, from: data), let pid = file.pid,
            pid > 0
        else { return nil }

        let state: ClaudeSession.State =
            switch file.status.flatMap(nonEmpty) {
            case "busy": .working
            case "waiting": .waiting(reason: file.waitingFor.flatMap(nonEmpty))
            case "shell", "idle", nil: .idle
            case let status?: .other(status)
            }
        let session = ClaudeSession(
            id: file.sessionId.flatMap(nonEmpty) ?? String(pid),
            pid: pid,
            name: file.name.flatMap(nonEmpty),
            folder: file.cwd.flatMap(nonEmpty),
            state: state,
            since: (file.statusUpdatedAt ?? file.startedAt).map {
                Date(timeIntervalSince1970: $0 / 1000)
            })
        return (session, file.procStart.flatMap(parseProcessStart))
    }

    /// Waiting sessions come first, longest wait on top. The rest are newest first.
    /// A session with no known time goes last in its group.
    static func sorted(_ sessions: [ClaudeSession]) -> [ClaudeSession] {
        func key(_ session: ClaudeSession) -> (group: Int, order: Double) {
            let since = session.since?.timeIntervalSince1970
            let longestFirst = since ?? .infinity
            let newestFirst = since.map { -$0 } ?? .infinity
            return switch session.state {
            case .waiting: (0, longestFirst)
            case .working: (1, newestFirst)
            case .other: (2, newestFirst)
            case .idle: (3, newestFirst)
            }
        }
        return sessions.sorted { key($0) < key($1) }
    }

    /// Parses a process start time like "Mon Dec 14 08:20:30 2026", in UTC.
    static func parseProcessStart(_ string: String) -> Date? {
        // Days below 10 may be padded with a space, as in "Dec  4".
        let words = string.split(separator: " ", omittingEmptySubsequences: true)
        return processStartFormatter.date(from: words.joined(separator: " "))
    }

    private static let processStartFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter
    }()

    /// Drops control characters and the direction overrides that can make text read
    /// differently from what it holds, since these strings reach notifications.
    static func nonEmpty(_ string: String) -> String? {
        let scalars = string.unicodeScalars.filter {
            $0.properties.generalCategory != .control && !$0.properties.isBidiControl
        }
        let cleaned = String(String.UnicodeScalarView(scalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

enum ProcessCheck {
    /// A crashed session leaves its file behind and its process ID may be reused, so
    /// the start time must match too. Assumes running when it can't tell.
    static func isRunning(_ pid: pid_t, startedAt start: Date?) -> Bool {
        let info: kinfo_proc
        switch KernelProcess.lookup(pid) {
        case .found(let found): info = found
        case .notFound: return false
        case .unknown: return true
        }
        guard let start else { return true }
        let started = info.kp_proc.p_starttime
        let actual = Date(
            timeIntervalSince1970: Double(started.tv_sec) + Double(started.tv_usec) / 1e6)
        // The file records whole seconds.
        return abs(actual.timeIntervalSince(start)) < 2
    }
}

// MARK: - File format

private struct SessionFile: Decodable {
    @Lenient var pid: Int32?
    @Lenient var sessionId: String?
    @Lenient var cwd: String?
    @Lenient var name: String?
    @Lenient var status: String?
    @Lenient var waitingFor: String?
    @Lenient var startedAt: Double?
    @Lenient var statusUpdatedAt: Double?
    @Lenient var procStart: String?
}
