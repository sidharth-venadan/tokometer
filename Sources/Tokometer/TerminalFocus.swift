import AppKit
import Darwin

/// Brings a session's terminal to the front, selecting its exact tab in iTerm2 and
/// Terminal. See specs/adr/0007-jump-to-session.md.
@MainActor
enum TerminalFocus {
    static func focus(_ session: ClaudeSession) {
        guard
            let app = KernelProcess.ancestors(of: session.pid).lazy
                .compactMap(NSRunningApplication.init(processIdentifier:))
                .first(where: { $0.activationPolicy == .regular })
        else {
            NSSound.beep()
            return
        }
        let source = KernelProcess.tty(of: session.pid).flatMap {
            script(for: app.bundleIdentifier, tty: $0)
        }
        Task {
            if let source { await run(source) }
            app.unhide()
            app.activate()
        }
    }

    /// In `osascript`, because `NSAppleScript` runs only on the main thread and would hold
    /// up the menu while a busy terminal answers. Long enough for the permission prompt.
    private static func run(_ source: String) async {
        _ = await ProcessRunner.run(
            URL(fileURLWithPath: "/usr/bin/osascript"), arguments: ["-e", source],
            timeout: .seconds(60))
    }

    static func script(for bundleID: String?, tty: String) -> String? {
        guard isTTYPath(tty) else { return nil }
        switch bundleID {
        case "com.googlecode.iterm2":
            return """
                tell application id "com.googlecode.iterm2"
                    repeat with w in windows
                        repeat with t in tabs of w
                            repeat with s in sessions of t
                                if tty of s is "\(tty)" then
                                    try
                                        set miniaturized of w to false
                                    end try
                                    tell w to select
                                    tell t to select
                                    tell s to select
                                    return true
                                end if
                            end repeat
                        end repeat
                    end repeat
                    return false
                end tell
                """
        case "com.apple.Terminal":
            return """
                tell application id "com.apple.Terminal"
                    repeat with w in windows
                        repeat with t in tabs of w
                            if tty of t is "\(tty)" then
                                try
                                    set miniaturized of w to false
                                end try
                                set selected of t to true
                                set index of w to 1
                                return true
                            end if
                        end repeat
                    end repeat
                    return false
                end tell
                """
        default:
            return nil
        }
    }

    /// Only kernel-reported device paths are put into a script.
    static func isTTYPath(_ path: String) -> Bool {
        guard path.hasPrefix("/dev/tty") else { return false }
        let name = path.dropFirst("/dev/tty".count)
        return !name.isEmpty && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}
