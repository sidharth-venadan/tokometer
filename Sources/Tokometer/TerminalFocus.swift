import AppKit
import Darwin

/// Brings a session's terminal to the front, selecting its exact tab in iTerm2 and
/// Terminal. See specs/adr/0007-jump-to-session.md.
@MainActor
enum TerminalFocus {
    static func focus(_ session: ClaudeSession) {
        guard
            let location = TerminalLocator.locate(
                pid: session.pid, process: ProcessTree.process, isApp: isRegularApp),
            let app = NSRunningApplication(processIdentifier: location.app)
        else {
            NSSound.beep()
            return
        }
        let source = location.tty.flatMap { script(for: app.bundleIdentifier, tty: $0) }
        Task {
            if let source { await run(source) }
            app.unhide()
            app.activate()
        }
    }

    private static func isRegularApp(_ pid: pid_t) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
    }

    /// In `osascript`, because `NSAppleScript` runs only on the main thread and would hold
    /// up the menu while a busy terminal answers. Long enough for the permission prompt.
    private static func run(_ source: String) async {
        _ = await ProcessRunner.run(
            URL(fileURLWithPath: "/usr/bin/osascript"), arguments: ["-e", source],
            timeout: .seconds(60))
    }

    static func script(for bundleID: String?, tty: String) -> String? {
        guard TerminalLocator.isTTYPath(tty) else { return nil }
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
}

enum TerminalLocator {
    struct Process: Equatable {
        let parent: pid_t
        let tty: String?
    }

    /// Walks up from the session's process to the first regular app, which is the
    /// terminal (or editor) it runs in.
    static func locate(
        pid: pid_t, process: (pid_t) -> Process?, isApp: (pid_t) -> Bool
    ) -> (app: pid_t, tty: String?)? {
        guard let session = process(pid) else { return nil }
        var current = session
        for _ in 0..<32 {
            let parent = current.parent
            guard parent > 1 else { return nil }
            if isApp(parent) { return (parent, session.tty) }
            guard let next = process(parent) else { return nil }
            current = next
        }
        return nil
    }

    /// Only kernel-reported device paths are put into a script.
    static func isTTYPath(_ path: String) -> Bool {
        guard path.hasPrefix("/dev/tty") else { return false }
        let name = path.dropFirst("/dev/tty".count)
        return !name.isEmpty && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

enum ProcessTree {
    static func process(_ pid: pid_t) -> TerminalLocator.Process? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        return .init(parent: info.kp_eproc.e_ppid, tty: ttyPath(info.kp_eproc.e_tdev))
    }

    static func ttyPath(_ device: dev_t) -> String? {
        guard device != -1 else { return nil }
        if let name = devname(device, mode_t(S_IFCHR)).map({ String(cString: $0) }),
            name != "??"
        {
            return "/dev/" + name
        }
        // Pseudo-terminals, in case the sandbox stops devname from scanning /dev.
        let major = (device >> 24) & 0xff
        let minor = device & 0xffffff
        return major == 16 ? "/dev/ttys" + String(format: "%03d", minor) : nil
    }
}
