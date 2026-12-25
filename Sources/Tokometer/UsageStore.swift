import AppKit
import Observation

@MainActor
@Observable
final class UsageStore {
    private(set) var snapshot: UsageSnapshot?
    private(set) var error: UsageReaderError?
    /// When the cache was last read, whether or not it had changed.
    private(set) var checkedAt: Date?
    /// Whether Claude Code is fetching new numbers.
    private(set) var isRefreshing = false
    private(set) var refreshError: UsageRefreshError?

    /// Hidden from the panel; see specs/adr/0012-hide-live-updates.md.
    private let liveUpdates = UserDefaults.standard.bool(forKey: Settings.liveUpdates)

    /// Older numbers are fetched again when the Usage tab opens or on a live update.
    private static let maxAge: TimeInterval = 5 * 60
    /// Time for the network to come back after a wake, so the refresh doesn't fail.
    private static let wakeDelay: Duration = .seconds(10)
    /// Older numbers get a warning in the panel.
    static let staleAge: TimeInterval = 10 * 60
    private let reader = UsageReader()
    private let refresher = UsageRefresher()
    @ObservationIgnored private var lastRefresh: Date?
    @ObservationIgnored private var reads = 0
    /// The last good read, before windows that have reset since are cleared.
    @ObservationIgnored private var lastRead:
        (snapshot: UsageSnapshot, version: UsageReader.Version)?
    @ObservationIgnored private var updateTimer: Timer?
    @ObservationIgnored private var resetTimer: Timer?

    init() {
        refresh()
        scheduleUpdates()
        // Timers don't fire during sleep, so catch up on wake.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(after: Self.wakeDelay) }
        }
    }

    /// Reads the saved numbers, then fetches new ones if they're old.
    private func refresh(after delay: Duration = .zero) {
        Task {
            await reload()
            try? await Task.sleep(for: delay)
            fetch()
        }
    }

    /// Has Claude Code fetch new numbers if the ones last read are old, or always when
    /// `force` is set. Failed attempts are also retried only once they're old.
    func fetch(force: Bool = false) {
        guard !isRefreshing else { return }
        if !force {
            let updatedAt = snapshot?.updatedAt ?? .distantPast
            let attempted = lastRefresh ?? .distantPast
            guard
                min(Date.now.timeIntervalSince(updatedAt), Date.now.timeIntervalSince(attempted))
                    > Self.maxAge
            else { return }
        }
        // Set right away, so the Usage tab doesn't open with a warning about old numbers.
        isRefreshing = true
        lastRefresh = .now
        Task {
            do throws(UsageRefreshError) {
                try await refresher.refresh()
                refreshError = nil
            } catch {
                refreshError = error
            }
            await reload()
            isRefreshing = false
        }
    }

    /// Reads the saved numbers off the main thread. Only the latest read started is shown.
    func reload() async {
        reads += 1
        let read = reads
        let (reader, version) = (reader, lastRead?.version)
        let result = await Task.detached {
            Result { () throws(UsageReaderError) in try reader.read(ifChangedFrom: version) }
        }.value
        guard read == reads else { return }

        checkedAt = .now
        switch result {
        case .success(let new):
            if let new { lastRead = new }
            error = nil
        case .failure(.noUsageData) where lastRead != nil:
            // Likely caught Claude Code mid-write: keep the last good numbers.
            break
        case .failure(let error):
            lastRead = nil
            self.error = error
        }
        showCurrent()
    }

    /// Shows the last read as of now, and updates it again when the next window resets.
    private func showCurrent() {
        let current = lastRead?.snapshot.asOf(.now)
        if current != snapshot { snapshot = current }

        resetTimer?.invalidate()
        resetTimer = nil
        guard let nextReset = current?.nextReset else { return }
        resetTimer = schedule(at: nextReset.addingTimeInterval(1)) { $0.showCurrent() }
    }

    private func scheduleUpdates() {
        guard liveUpdates else { return }
        updateTimer = schedule(at: .now.addingTimeInterval(60), every: 60) { $0.refresh() }
    }

    private func schedule(
        at date: Date, every interval: TimeInterval = 0,
        _ action: @escaping @MainActor (UsageStore) -> Void
    ) -> Timer {
        let timer = Timer(fire: date, interval: interval, repeats: interval > 0) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
