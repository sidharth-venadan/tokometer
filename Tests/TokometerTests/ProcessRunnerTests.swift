import Foundation
import Testing

@testable import Tokometer

struct ProcessRunnerTests {
    private let shell = URL(fileURLWithPath: "/bin/sh")

    @Test func reportsTheExitStatus() async {
        let result = await ProcessRunner.run(
            shell, arguments: ["-c", "exit 3"], timeout: .seconds(5))
        #expect(result.status == .exited(3))
    }

    @Test func reportsAMissingExecutable() async {
        let result = await ProcessRunner.run(
            URL(fileURLWithPath: "/nonexistent/tool"), arguments: [], timeout: .seconds(5))
        #expect(result.status == .couldNotLaunch)
    }

    @Test func readsOutputLargerThanThePipeBuffer() async {
        let result = await ProcessRunner.run(
            shell, arguments: ["-c", "head -c 200000 /dev/zero | tr '\\0' a"],
            timeout: .seconds(10), capturesOutput: true)
        #expect(result.status == .exited(0))
        #expect(result.output.count == 200_000)
    }

    @Test func doesNotWaitForAChildLeftHoldingThePipe() async {
        let start = ContinuousClock.now
        let result = await ProcessRunner.run(
            shell, arguments: ["-c", "echo found; sleep 5 &"], timeout: .seconds(10),
            capturesOutput: true)
        #expect(result.status == .exited(0))
        #expect(result.output == "found\n")
        #expect(ContinuousClock.now - start < .seconds(3))
    }

    @Test func killsAProcessThatIgnoresTermination() async {
        let start = ContinuousClock.now
        let result = await ProcessRunner.run(
            shell, arguments: ["-c", "trap '' TERM; exec sleep 30"], timeout: .milliseconds(200))
        #expect(result.status == .timedOut)
        #expect(ContinuousClock.now - start < ProcessRunner.killDelay + .seconds(3))
    }

    @Test func stopsWhatATimedOutProcessStarted() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("tokometer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appendingPathComponent("child.pid")

        let result = await ProcessRunner.run(
            shell,
            arguments: ["-c", "trap '' TERM; sleep 30 & echo $! > '\(pidFile.path)'; wait"],
            timeout: .milliseconds(200))
        #expect(result.status == .timedOut)

        let text = try String(contentsOf: pidFile, encoding: .utf8)
        let child = try #require(pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(for: .milliseconds(200))
        #expect(kill(child, 0) == -1)
    }
}
