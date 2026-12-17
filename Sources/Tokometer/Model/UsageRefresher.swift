import Foundation

enum UsageRefreshError: Error, Equatable {
    case claudeNotFound
    case couldNotLaunch
    case failed(status: Int32)
    case timedOut
}

/// Asks Claude Code to fetch the latest usage, which it then saves to `~/.claude.json`.
/// Claude Code saves it only when `/usage` runs, not during ordinary sessions.
actor UsageRefresher {
    let home: URL
    let timeout: Duration
    /// Kept so the login shell isn't asked again on every refresh.
    private var claude: URL?

    static let defaultTimeout: Duration = .seconds(30)

    init(home: URL = Home.directory, timeout: Duration = defaultTimeout) {
        self.home = home
        self.timeout = timeout
    }

    /// No transcript, hooks or MCP servers, so the run doesn't start anything of the
    /// user's. It still writes a session file, which `SessionReader` skips.
    static let arguments = [
        "-p", "/usage", "--no-session-persistence", "--strict-mcp-config",
        "--settings", #"{"disableAllHooks":true}"#,
    ]

    func refresh() async throws(UsageRefreshError) {
        if let known = claude, !FileManager.default.isExecutableFile(atPath: known.path) {
            claude = nil
        }
        if claude == nil { claude = await findClaude() }
        guard let claude else { throw .claudeNotFound }
        let result = await ProcessRunner.run(
            claude, arguments: Self.arguments, directory: home,
            environment: environment(for: claude), timeout: timeout)
        switch result.status {
        case .exited(0): return
        case .exited(let status): throw .failed(status: status)
        case .couldNotLaunch: throw .couldNotLaunch
        case .timedOut: throw .timedOut
        }
    }

    /// Apps don't get the shell's `PATH`, so look where installers put `claude`, then ask
    /// the login shell.
    nonisolated func findClaude(
        isExecutable: @Sendable (String) -> Bool = {
            FileManager.default.isExecutableFile(atPath: $0)
        }
    ) async -> URL? {
        if let known = Self.candidates(home: home).first(where: { isExecutable($0.path) }) {
            return known
        }
        let shell = getpwuid(getuid())?.pointee.pw_shell.map { String(cString: $0) }
        guard let shell, isExecutable(shell) else { return nil }
        let result = await ProcessRunner.run(
            URL(fileURLWithPath: shell), arguments: ["-lc", "command -v claude"],
            directory: home, environment: ["HOME": home.path], timeout: .seconds(10),
            capturesOutput: true)
        guard case .exited(0) = result.status,
            let path = result.output.split(separator: "\n").last.map(String.init),
            path.hasPrefix("/"), isExecutable(path)
        else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func candidates(home: URL) -> [URL] {
        [
            home.appendingPathComponent(".local/bin/claude"),
            home.appendingPathComponent(".claude/local/claude"),
            URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
            URL(fileURLWithPath: "/usr/local/bin/claude"),
        ]
    }

    /// `claude`'s own folder goes first on `PATH`, for installs that need a `node` beside it.
    private func environment(for claude: URL) -> [String: String] {
        let inherited = ProcessInfo.processInfo.environment
        let path = [claude.deletingLastPathComponent().path, inherited["PATH"] ?? "/usr/bin:/bin"]
        var environment = inherited
        environment["HOME"] = home.path
        environment["PATH"] = path.joined(separator: ":")
        return environment
    }
}
