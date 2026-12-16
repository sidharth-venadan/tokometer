import Darwin
import Foundation

struct ClaudeSession: Identifiable, Equatable, Sendable {
    enum State: Equatable {
        case working
        case waiting(reason: String?)
        case idle
        /// A status this version doesn't know.
        case other(String)
    }

    let id: String
    let pid: pid_t
    let name: String?
    let folder: String?
    let state: State
    /// When the session entered its current state.
    let since: Date?

    var needsAttention: Bool {
        if case .waiting = state { return true }
        return false
    }
}

/// Never opens the `.key` files beside the session files, which hold tokens.
struct SessionReader: Sendable {
    var directory = UsageReader.homeDirectory.appendingPathComponent(".claude/sessions")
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
            $0.properties.generalCategory != .control && !directionControls.contains($0.value)
        }
        let cleaned = String(String.UnicodeScalarView(scalars))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static let directionControls: Set<UInt32> = [
        0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067,
        0x2068, 0x2069,
    ]
}

enum ProcessCheck {
    /// A crashed session leaves its file behind and its process ID may be reused, so
    /// the start time must match too. Assumes running when it can't tell.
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
