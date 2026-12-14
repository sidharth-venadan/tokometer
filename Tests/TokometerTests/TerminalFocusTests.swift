import Darwin
import Testing

@testable import Tokometer

struct TerminalFocusTests {
    /// claude → zsh → login → iTermServer → iTerm2, as seen on a real install.
    private let tree: [pid_t: TerminalLocator.Process] = [
        14748: .init(parent: 62478, tty: "/dev/ttys004"),
        62478: .init(parent: 62475, tty: "/dev/ttys004"),
        62475: .init(parent: 23540, tty: "/dev/ttys004"),
        23540: .init(parent: 23532, tty: nil),
        23532: .init(parent: 1, tty: nil),
    ]

    @Test func findsTheTerminalAboveTheSession() throws {
        let location = try #require(
            TerminalLocator.locate(pid: 14748, process: { tree[$0] }, isApp: { $0 == 23532 }))
        #expect(location.app == 23532)
        #expect(location.tty == "/dev/ttys004")
    }

    @Test func givesUpWithoutAnApp() {
        #expect(
            TerminalLocator.locate(pid: 14748, process: { tree[$0] }, isApp: { _ in false }) == nil)
        #expect(
            TerminalLocator.locate(pid: 999, process: { tree[$0] }, isApp: { _ in true }) == nil)
    }

    @Test func doesNotLoopForever() {
        let cycle: [pid_t: TerminalLocator.Process] = [
            10: .init(parent: 11, tty: nil), 11: .init(parent: 10, tty: nil),
        ]
        #expect(
            TerminalLocator.locate(pid: 10, process: { cycle[$0] }, isApp: { _ in false }) == nil)
    }

    @Test func scriptsOnlyKnownTerminalsAndSafeTTYs() async {
        await MainActor.run {
            #expect(
                TerminalFocus.script(for: "com.googlecode.iterm2", tty: "/dev/ttys004")?
                    .contains(#"tty of s is "/dev/ttys004""#) == true)
            #expect(TerminalFocus.script(for: "com.apple.Terminal", tty: "/dev/ttys004") != nil)
            #expect(TerminalFocus.script(for: "com.mitchellh.ghostty", tty: "/dev/ttys004") == nil)
            #expect(
                TerminalFocus.script(for: "com.apple.Terminal", tty: #"/dev/ttys0" & quit"#) == nil)
        }
    }

    @Test func namesPseudoTerminals() {
        #expect(ProcessTree.ttyPath(16 << 24 | 4) == "/dev/ttys004")
        #expect(ProcessTree.ttyPath(-1) == nil)
    }
}
