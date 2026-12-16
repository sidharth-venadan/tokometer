import Foundation

enum UsageRefreshError: Error, Equatable {
    case claudeNotFound
    case failed(status: Int32)
    case timedOut
}

/// Asks Claude Code to fetch the latest usage, which it then saves to `~/.claude.json`.
/// Claude Code saves it only when `/usage` runs, not during ordinary sessions.
struct UsageRefresher: Sendable {
    var home = UsageReader.homeDirectory
    var timeout: Duration = .seconds(30)

    /// No session file, transcript, hooks or MCP servers, so the run doesn't show up
    /// as a session or start anything of the user's.
    static let arguments = [
        "-p", "/usage", "--no-session-persistence", "--strict-mcp-config",
        "--settings", #"{"disableAllHooks":true}"#,
    ]

    func refresh() async throws(UsageRefreshError) {
        guard let claude = await findClaude() else { throw .claudeNotFound }
        let result = await Self.run(
            claude, arguments: Self.arguments, directory: home,
            environment: environment(for: claude), timeout: timeout)
        switch result {
        case .exited(0): return
        case .exited(let status): throw .failed(status: status)
        case .timedOut: throw .timedOut
        }
    }

    /// Apps don't get the shell's `PATH`, so look where installers put `claude`, then ask
    /// the login shell.
    func findClaude(
        isExecutable: (String) -> Bool = FileManager.default.isExecutableFile
    ) async -> URL? {
        if let known = Self.candidates(home: home).first(where: { isExecutable($0.path) }) {
            return known
        }
        let shell = getpwuid(getuid())?.pointee.pw_shell.map { String(cString: $0) }
        guard let shell, isExecutable(shell) else { return nil }
        let result = await Self.run(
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

    // MARK: - Running a process

    enum Status: Equatable {
        case exited(Int32)
        case timedOut
    }

    private static func run(
        _ executable: URL, arguments: [String], directory: URL, environment: [String: String],
        timeout: Duration
    ) async -> Status {
        await run(
            executable, arguments: arguments, directory: directory, environment: environment,
            timeout: timeout, capturesOutput: false
        ).status
    }

    /// Output is read once the process ends, so it's only for short answers.
    private static func run(
        _ executable: URL, arguments: [String], directory: URL, environment: [String: String],
        timeout: Duration, capturesOutput: Bool
    ) async -> (status: Status, output: String) {
        await Task.detached {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.environment = environment
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let pipe = Pipe()
            process.standardOutput = capturesOutput ? pipe : FileHandle.nullDevice
            do { try process.run() } catch { return (.exited(-1), "") }

            let deadline = ContinuousClock.now + timeout
            while process.isRunning {
                guard ContinuousClock.now < deadline else {
                    process.terminate()
                    process.waitUntilExit()
                    return (.timedOut, "")
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            let output =
                capturesOutput
                ? String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                : ""
            return (.exited(process.terminationStatus), output)
        }.value
    }
}
