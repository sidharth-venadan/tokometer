import Foundation

/// Runs a process without holding a thread while it runs. One still running at its timeout
/// gets SIGTERM, then SIGKILL. `Process` starts the child in its own process group, and
/// both signals go to the whole group, reaching anything the child started.
enum ProcessRunner {
    enum Status: Equatable {
        case exited(Int32)
        case timedOut
        case couldNotLaunch
    }

    static let killDelay: Duration = .seconds(2)

    static func run(
        _ executable: URL, arguments: [String], directory: URL? = nil,
        environment: [String: String]? = nil, timeout: Duration, capturesOutput: Bool = false
    ) async -> (status: Status, output: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        if let environment { process.environment = environment }
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice

        // A file, not a pipe: it can't fill up and stall the process, and a leftover child
        // that still has it open doesn't hold up reading it.
        let output = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        if capturesOutput, FileManager.default.createFile(atPath: output.path, contents: nil) {
            process.standardOutput = try? FileHandle(forWritingTo: output)
        }
        defer { if capturesOutput { try? FileManager.default.removeItem(at: output) } }

        let timeLimit = Task.detached { () -> Bool in
            guard (try? await Task.sleep(for: timeout)) != nil, process.isRunning else {
                return false
            }
            process.terminate()
            try? await Task.sleep(for: killDelay)
            if process.isRunning { kill(-process.processIdentifier, SIGKILL) }
            return true
        }
        let status: Int32? = await withCheckedContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: nil)
            }
        }
        timeLimit.cancel()
        guard let status else { return (.couldNotLaunch, "") }
        let text =
            capturesOutput
            ? String(decoding: (try? Data(contentsOf: output)) ?? Data(), as: UTF8.self) : ""
        return (await timeLimit.value ? .timedOut : .exited(status), text)
    }
}
