import Darwin
import Testing

@testable import Tokometer

struct TerminalFocusTests {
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
}
