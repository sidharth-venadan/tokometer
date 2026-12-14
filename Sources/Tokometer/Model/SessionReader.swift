import Darwin
import Foundation

/// A running Claude Code session.
struct ClaudeSession: Identifiable, Equatable {
    enum State: Equatable {
        /// Claude is working.
        case working
        /// Claude needs the user, such as to approve a tool or answer a question.
        case waiting(reason: String?)
        /// At the prompt, waiting for the next message.
        case idle
        /// A status this version doesn't know, as Claude Code wrote it.
        case other(String)
    }

    let id: String
    let pid: pid_t
    /// The session's title, such as "Fix login redirect", when it has one.
    let name: String?
    /// The folder Claude Code was started in.
    let folder: String?
    let state: State
    /// When the session entered its current state.
    let since: Date?

    var needsAttention: Bool {
        if case .waiting = state { return true }
        return false
    }
}

/// Reads the sessions Claude Code lists in `~/.claude/sessions/`.
///
/// Claude Code writes one `<pid>.json` file there per running session, and keeps
/// its status up to date. It also keeps `.key` files there, which hold tokens:
/// those are never opened.
struct SessionReader {
    var directory = UsageReader.homeDirectory.appendingPathComponent(".claude/sessions")
    /// Whether the session's process is still the one that wrote the file.
    var isRunning: (pid_t, Date?) -> Bool = ProcessCheck.isRunning

    /// Larger than any real session file, so only something else is refused.
    private static let maxFileSize = 1 << 20

    /// The running sessions, the ones needing attention first. Empty without the folder.
    func read() -> [ClaudeSession] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: Array(keys))) ?? []
        let sessions = files.compactMap { url -> ClaudeSession? in
            guard url.pathExtension == "json",
                let values = try? url.resourceValues(forKeys: keys),
                values.isRegularFile == true, (values.fileSize ?? 0) <= Self.maxFileSize,
                let data = try? Data(contentsOf: url),
                let (session, processStart) = Self.parse(data),
                isRunning(session.pid, processStart)
            else { return nil }
            return session
        }
        return Self.sorted(sessions)
    }

    /// Parses one session file, with the start time of the process that wrote it.
    ///
    /// The format isn't a public API: anything unexpected in a field drops only that field,
    /// but a file without a process ID isn't a session.
    static func parse(_ data: Data) -> (ClaudeSession, processStart: Date?)? {
        let decoder = JSONDecoder()
        guard let file = try? decoder.decode(SessionFile.self, from: data), let pid = file.pid,
            pid > 0
        else { return nil }

        let state: ClaudeSession.State =
            switch file.status {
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

    /// Sessions that need attention, then working, then idle; the latest change first.
    static func sorted(_ sessions: [ClaudeSession]) -> [ClaudeSession] {
        func rank(_ state: ClaudeSession.State) -> Int {
            switch state {
            case .waiting: 0
            case .working: 1
            case .other: 2
            case .idle: 3
            }
        }
        return sessions.sorted {
            let (left, right) = (rank($0.state), rank($1.state))
            if left != right { return left < right }
            return ($0.since ?? .distantPast) > ($1.since ?? .distantPast)
        }
    }

    /// Parses a process start time like "Mon Dec 14 08:20:30 2026", in UTC.
    static func parseProcessStart(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        // Days below 10 may be padded with a space, as in "Dec  4".
        let words = string.split(separator: " ", omittingEmptySubsequences: true)
        return formatter.date(from: words.joined(separator: " "))
    }

    private static func nonEmpty(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum ProcessCheck {
    /// Whether `pid` is running and, when `start` is known, started then.
    ///
    /// A crashed session leaves its file behind, and its process ID may be reused,
    /// so a match on the ID alone isn't enough. Assumes running when it can't tell.
    static func isRunning(_ pid: pid_t, startedAt start: Date?) -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return true }
        guard size > 0 else { return false }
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
    let pid: Int32?
    let sessionId: String?
    let cwd: String?
    let name: String?
    let status: String?
    let waitingFor: String?
    let startedAt: Double?
    let statusUpdatedAt: Double?
    let procStart: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        pid = container.lenient(.pid)
        sessionId = container.lenient(.sessionId)
        cwd = container.lenient(.cwd)
        name = container.lenient(.name)
        status = container.lenient(.status)
        waitingFor = container.lenient(.waitingFor)
        startedAt = container.lenient(.startedAt)
        statusUpdatedAt = container.lenient(.statusUpdatedAt)
        procStart = container.lenient(.procStart)
    }

    private enum Key: CodingKey {
        case pid, sessionId, cwd, name, status, waitingFor, startedAt, statusUpdatedAt, procStart
    }
}
