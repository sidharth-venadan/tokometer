import Foundation
import Testing

@testable import Tokometer

struct SessionReaderTests {
    @Test func readsASession() throws {
        let (session, processStart) = try #require(
            SessionReader.parse(
                session(
                    pid: 14748, status: "busy",
                    extra: #""name": "Fix login", "procStart": "Mon Dec 14 08:20:30 2026""#)))

        #expect(session.id == "session-14748")
        #expect(session.pid == 14748)
        #expect(session.name == "Fix login")
        #expect(session.folder == "/Users/me/Dev/app")
        #expect(session.state == .working)
        #expect(session.since == Date(timeIntervalSince1970: 1_797_241_660.303))
        #expect(processStart == (try Date("2026-12-14T08:20:30Z", strategy: .iso8601)))
    }

    @Test(arguments: [
        ("busy", nil, ClaudeSession.State.working),
        ("waiting", "input needed", .waiting(reason: "input needed")),
        ("waiting", "  ", .waiting(reason: nil)),
        ("shell", nil, .idle),
        ("idle", nil, .idle),
        ("compacting", nil, .other("compacting")),
    ])
    func readsEachState(status: String, waitingFor: String?, expected: ClaudeSession.State) throws {
        let extra = waitingFor.map { #""waitingFor": "\#($0)""# } ?? #""version": "2.1.346""#
        let (session, _) = try #require(
            SessionReader.parse(session(pid: 1, status: status, extra: extra)))
        #expect(session.state == expected)
        #expect(session.needsAttention == (status == "waiting"))
    }

    @Test func toleratesOddFieldsButNeedsAProcess() throws {
        let odd = Data(
            #"{"pid": 7, "status": 3, "name": "", "cwd": null, "statusUpdatedAt": "soon"}"#.utf8)
        let (session, processStart) = try #require(SessionReader.parse(odd))
        #expect(session.id == "7")
        #expect(session.state == .idle)
        #expect(session.name == nil)
        #expect(session.since == nil)
        #expect(processStart == nil)

        #expect(SessionReader.parse(Data(#"{"status": "busy"}"#.utf8)) == nil)
        #expect(SessionReader.parse(Data(#"{"pid": -1}"#.utf8)) == nil)
        #expect(SessionReader.parse(Data("not json".utf8)) == nil)
    }

    @Test func dropsControlAndDirectionCharacters() {
        #expect(SessionReader.nonEmpty("Fix\u{202E}nigol\u{0007}\n") == "Fixnigol")
        #expect(SessionReader.nonEmpty("\u{200F}\u{0000} ") == nil)
        #expect(SessionReader.nonEmpty("👩‍💻 ship it") == "👩‍💻 ship it")
    }

    @Test func parsesSpacePaddedProcessStarts() throws {
        #expect(
            SessionReader.parseProcessStart("Fri Dec  4 08:15:41 2026")
                == (try Date("2026-12-04T08:15:41Z", strategy: .iso8601)))
        #expect(SessionReader.parseProcessStart("yesterday") == nil)
    }

    @Test func readsOnlyLiveSessionFilesAndPutsWaitingFirst() throws {
        let folder = try temporaryFolder()
        try session(pid: 10, status: "shell", updatedAt: 3000).write(
            to: folder.appending(path: "10.json"))
        try session(pid: 11, status: "busy", updatedAt: 1000).write(
            to: folder.appending(path: "11.json"))
        try session(pid: 12, status: "waiting", updatedAt: 500).write(
            to: folder.appending(path: "12.json"))
        try session(pid: 13, status: "busy", updatedAt: 2000).write(
            to: folder.appending(path: "13.json"))
        // A session whose process has ended.
        try session(pid: 99, status: "waiting").write(to: folder.appending(path: "99.json"))
        // Token files and anything else are never read.
        try Data("secret".utf8).write(to: folder.appending(path: "10.abc.key"))
        try session(pid: 14, status: "busy").write(to: folder.appending(path: "14.json.tmp"))
        try FileManager.default.createDirectory(
            at: folder.appending(path: "15.json"), withIntermediateDirectories: false)

        let reader = SessionReader(directory: folder) { pid, _ in pid != 99 }

        #expect(reader.read().map(\.pid) == [12, 13, 11, 10])
    }

    @Test func putsLongestWaitFirstAndOthersNewestFirst() {
        func session(_ pid: pid_t, _ state: ClaudeSession.State, since: Double?) -> ClaudeSession {
            ClaudeSession(
                id: String(pid), pid: pid, name: nil, folder: nil, state: state,
                since: since.map { Date(timeIntervalSince1970: $0) })
        }
        let sessions = [
            session(8, .idle, since: nil),
            session(1, .idle, since: 100),
            session(2, .waiting(reason: nil), since: nil),
            session(3, .working, since: 100),
            session(4, .waiting(reason: "Bash"), since: 300),
            session(5, .idle, since: 200),
            session(6, .waiting(reason: nil), since: 100),
            session(7, .working, since: 200),
        ]

        #expect(SessionReader.sorted(sessions).map(\.pid) == [6, 4, 2, 7, 3, 5, 1, 8])
    }

    @Test func skipsPipesLinksAndOversizedFiles() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try session(pid: 10, status: "busy").write(to: folder.appending(path: "10.json"))
        // A pipe with no writer would block a plain read forever.
        #expect(mkfifo(folder.appending(path: "11.json").path, 0o600) == 0)
        try FileManager.default.createSymbolicLink(
            at: folder.appending(path: "12.json"),
            withDestinationURL: folder.appending(path: "10.json"))
        try (session(pid: 13, status: "busy") + Data(repeating: 0x20, count: 1 << 20)).write(
            to: folder.appending(path: "13.json"))

        let reader = SessionReader(directory: folder) { _, _ in true }

        #expect(reader.read().map(\.pid) == [10])
    }

    @Test func readsNothingWithoutTheFolder() {
        let reader = SessionReader(directory: URL(fileURLWithPath: "/nonexistent/sessions"))
        #expect(reader.read().isEmpty)
    }

    @Test func checksTheProcessAndWhenItStarted() throws {
        let pid = getpid()
        #expect(ProcessCheck.isRunning(pid, startedAt: nil))
        // This process didn't start at the epoch, so its ID must have been reused.
        #expect(!ProcessCheck.isRunning(pid, startedAt: Date(timeIntervalSince1970: 0)))
        #expect(!ProcessCheck.isRunning(99_999_999, startedAt: nil))
    }

    @Test func skipsSessionsTheAppStarted() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        defer { child.terminate() }
        for pid in [child.processIdentifier, getppid()] {
            try session(pid: pid, status: "busy").write(to: folder.appending(path: "\(pid).json"))
        }

        let reader = SessionReader(directory: folder) { _, _ in true }

        #expect(reader.read().map(\.pid) == [getppid()])
    }

    @Test func followsParentsToAnAncestor() {
        #expect(KernelProcess.ancestors(of: getpid()).first == getppid())
        #expect(!KernelProcess.ancestors(of: getppid()).contains(getpid()))
        #expect(KernelProcess.ancestors(of: 99_999_999).isEmpty)
    }

    /// A session file shaped like the ones Claude Code wrote in December 2026.
    private func session(
        pid: Int32, status: String, updatedAt: Double = 1_797_241_660_303,
        extra: String = #""version": "2.1.346""#
    ) -> Data {
        Data(
            """
            {"pid": \(pid), "sessionId": "session-\(pid)", "cwd": "/Users/me/Dev/app",
             "startedAt": 1797236433933, "kind": "interactive", "entrypoint": "cli",
             "status": "\(status)", "updatedAt": \(updatedAt), "statusUpdatedAt": \(updatedAt),
             \(extra)}
            """.utf8)
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
