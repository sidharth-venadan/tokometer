import AppKit
import CoreServices
import Observation

/// Re-checks every 30 seconds as well as on file changes, to drop sessions whose
/// process ended without removing its file.
@MainActor
@Observable
final class SessionStore {
    private(set) var sessions: [ClaudeSession] = []

    /// Stored, so views that show only the count don't update on every status change.
    private(set) var waitingCount = 0
    private let reader: SessionReader
    private let notifier: SessionNotifier
    @ObservationIgnored private var hasRead = false
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isReading = false
    @ObservationIgnored private var readsAgain = false

    init(reader: SessionReader = SessionReader(), notifier: SessionNotifier) {
        self.reader = reader
        self.notifier = notifier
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

    /// Reads off the main thread. Changes that arrive during a read are taken in one more read.
    func reload() {
        guard !isReading else {
            readsAgain = true
            return
        }
        isReading = true
        let reader = reader
        Task {
            show(await Task.detached { reader.read() }.value)
            isReading = false
            if readsAgain {
                readsAgain = false
                reload()
            }
        }
    }

    private func show(_ current: [ClaudeSession]) {
        notifier.sessionsChanged(from: hasRead ? sessions : nil, to: current)
        hasRead = true
        if current != sessions { sessions = current }
        let waiting = current.count { $0.needsAttention }
        if waiting != waitingCount { waitingCount = waiting }
        // The folder may not exist until Claude Code first runs.
        if watcher == nil {
            watcher = FolderWatcher(url: reader.directory) { [weak self] in self?.reload() }
        }
    }
}

@MainActor
private final class FolderWatcher {
    // Set once in `init`, then read only by `deinit`.
    nonisolated(unsafe) private var stream: FSEventStreamRef?
    private let onChange: @MainActor () -> Void

    init?(url: URL, onChange: @escaping @MainActor () -> Void) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder),
            isFolder.boolValue
        else { return nil }
        self.onChange = onChange

        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil,
            release: nil, copyDescription: nil)
        // Token files change beside the session files but never change what's shown.
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            let paths = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            guard let info,
                (0..<count).contains(where: { !String(cString: paths[$0]).hasSuffix(".key") })
            else { return }
            MainActor.assumeIsolated {
                Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
            }
        }
        guard
            let stream = FSEventStreamCreate(
                nil, callback, &context, [url.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.3,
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
