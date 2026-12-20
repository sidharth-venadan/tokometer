import Foundation

/// Runs a process without holding a thread while it runs. Output is read as it arrives,
/// so a full pipe can't stall the process, and a process still running at its timeout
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
        environment: [String: String]? = nil, timeout: Duration, capturesOutput: Bool = false,
        outputLimit: Int = 1 << 20
    ) async -> (status: Status, output: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        if let environment { process.environment = environment }
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let output = capturesOutput ? OutputCollector(limit: outputLimit) : nil
        process.standardOutput = output?.pipe ?? FileHandle.nullDevice
        let timedOut = Flag()

        let status: Int32? = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                process.terminationHandler = {
                    continuation.resume(returning: $0.terminationStatus)
                }
                do {
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(returning: nil)
                    return
                }
                output?.start()
                Task.detached { await stop(process, after: timeout, marking: timedOut) }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        // Doesn't wait for end of file, which a leftover child holding the pipe could delay.
        let text = output?.finish() ?? ""
        guard let status else { return (.couldNotLaunch, "") }
        return (timedOut.isSet ? .timedOut : .exited(status), text)
    }

    private static func stop(_ process: Process, after timeout: Duration, marking timedOut: Flag)
        async
    {
        try? await Task.sleep(for: timeout)
        guard process.isRunning else { return }
        timedOut.set()
        process.terminate()
        try? await Task.sleep(for: killDelay)
        if process.isRunning { kill(-process.processIdentifier, SIGKILL) }
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

private final class OutputCollector: @unchecked Sendable {
    let pipe = Pipe()
    private let limit: Int
    private let lock = NSLock()
    private var data = Data()
    private var isFinished = false

    init(limit: Int) {
        self.limit = limit
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
    }

    func start() {
        pipe.fileHandleForReading.readabilityHandler = { [self] handle in
            let more = lock.withLock { !isFinished && drain() }
            if !more { handle.readabilityHandler = nil }
        }
    }

    func finish() -> String {
        pipe.fileHandleForReading.readabilityHandler = nil
        return lock.withLock {
            if !isFinished { _ = drain() }
            isFinished = true
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// Reads what's waiting in the pipe. False at end of file or on an error.
    private func drain() -> Bool {
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        var buffer = [UInt8](repeating: 0, count: 16 << 10)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else { return count < 0 && errno == EAGAIN }
            data.append(contentsOf: buffer[..<min(count, max(0, limit - data.count))])
        }
    }
}
