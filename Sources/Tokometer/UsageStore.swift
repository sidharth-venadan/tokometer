import AppKit
import Observation

@MainActor
@Observable
final class UsageStore {
    private(set) var snapshot: UsageSnapshot?
    private(set) var error: UsageReaderError?
    /// When the cache was last read, whether or not it had changed.
    private(set) var checkedAt: Date?

    /// Re-reads the cache every minute. When off, it's read only when the panel opens.
    var liveUpdates = UserDefaults.standard.bool(forKey: liveUpdatesKey) {
        didSet {
            UserDefaults.standard.set(liveUpdates, forKey: Self.liveUpdatesKey)
            scheduleUpdates()
        }
    }

    private static let liveUpdatesKey = "liveUpdates"
    private let reader = UsageReader()
    /// The last good read, before windows that have reset since are cleared.
    @ObservationIgnored private var lastRead:
        (snapshot: UsageSnapshot, version: UsageReader.Version)?
    @ObservationIgnored private var updateTimer: Timer?
    @ObservationIgnored private var resetTimer: Timer?

    init() {
        reload()
        scheduleUpdates()
        // Timers don't fire during sleep, so catch up on wake.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    /// Reads the cache if it changed, then shows it as of now.
    func reload() {
        checkedAt = .now
        do {
            if let read = try reader.read(ifChangedFrom: lastRead?.version) {
                lastRead = read
            }
            error = nil
        } catch .noUsageData where lastRead != nil {
            // Likely caught Claude Code mid-write: keep the last good numbers.
        } catch {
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
        updateTimer?.invalidate()
        updateTimer = nil
        guard liveUpdates else { return }
        updateTimer = schedule(at: .now.addingTimeInterval(60), every: 60) { $0.reload() }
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
