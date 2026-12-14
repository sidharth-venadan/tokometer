import AppKit
import CoreServices
import Observation

/// Keeps the list of running Claude Code sessions current.
///
/// Watches `~/.claude/sessions/` for changes, so a session that needs attention
/// shows within about a second. Also re-checks every 30 seconds, to drop sessions
/// whose process ended without removing its file.
@MainActor
@Observable
final class SessionStore {
    private(set) var sessions: [ClaudeSession] = []

    /// How many sessions need the user.
    var waitingCount: Int { sessions.count { $0.needsAttention } }

    private let reader: SessionReader
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var timer: Timer?

    init(reader: SessionReader = SessionReader()) {
        self.reader = reader
        reload()
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        let current = reader.read()
        if current != sessions { sessions = current }
        // The folder may not exist until Claude Code first runs.
        if watcher == nil {
            watcher = FolderWatcher(url: reader.directory) { [weak self] in self?.reload() }
        }
    }
}

/// Calls back on the main queue when anything in a folder changes, including
/// files rewritten in place.
@MainActor
private final class FolderWatcher {
    // Set once in `init`, then read only by `deinit`.
    nonisolated(unsafe) private var stream: FSEventStreamRef?
    private let onChange: @MainActor () -> Void

    /// `nil` when the folder doesn't exist or can't be watched.
    init?(url: URL, onChange: @escaping @MainActor () -> Void) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder),
            isFolder.boolValue
        else { return nil }
        self.onChange = onChange

        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil,
            release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            MainActor.assumeIsolated {
                Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
            }
        }
        guard
            let stream = FSEventStreamCreate(
                nil, callback, &context, [url.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.3,  // seconds to coalesce bursts of writes
                FSEventStreamCreateFlags(
                    kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer))
        else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
