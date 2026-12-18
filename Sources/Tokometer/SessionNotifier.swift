import Foundation
import Observation
import UserNotifications

/// Posts a notification when a session starts waiting for the user, and when a watched
/// session finishes or starts waiting. Both off by default.
/// See specs/adr/0009-waiting-notifications.md and specs/adr/0011-watch-a-session.md.
@MainActor
@Observable
final class SessionNotifier: NSObject {
    var isEnabled = UserDefaults.standard.bool(forKey: Settings.notifyWhenWaiting) {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Settings.notifyWhenWaiting)
            if isEnabled {
                requestPermission()
            } else if watched.isEmpty {
                permissionCheck?.cancel()
                permissionDenied = false
                center?.removeAllDeliveredNotifications()
            }
        }
    }
    /// Set when macOS won't show Tokometer's notifications.
    private(set) var permissionDenied = false
    /// Sessions whose bell is on. Dropped when the session ends.
    private(set) var watched: Set<ClaudeSession.ID> = []

    nonisolated private static let sessionKey = "sessionID"
    /// Kept so a click can reach a session that has stopped waiting since.
    @ObservationIgnored private var sessions: [ClaudeSession.ID: ClaudeSession] = [:]
    /// Only the latest check sets `permissionDenied`, so an older answer can't overwrite it.
    @ObservationIgnored private var permissionCheck: Task<Void, Never>?

    /// Nil outside an app bundle, as in tests, where the notification center crashes.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    override init() {
        super.init()
        center?.delegate = self
        if isEnabled { requestPermission() }
    }

    func isWatching(_ session: ClaudeSession) -> Bool {
        watched.contains(session.id)
    }

    func toggleWatching(_ session: ClaudeSession) {
        if watched.remove(session.id) == nil {
            watched.insert(session.id)
            if !isEnabled { requestPermission() }
        }
    }

    /// `previous` is nil on the first read, so sessions already waiting at launch stay quiet.
    func sessionsChanged(from previous: [ClaudeSession]?, to current: [ClaudeSession]) {
        sessions = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let live = watched.filter { sessions[$0] != nil }
        if live != watched { watched = live }
        guard let previous, let center else { return }

        let stale =
            Self.stoppedWaiting(previous: previous, current: current)
            + Self.resumed(previous: previous, current: current)
        if !stale.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: stale)
        }
        let waiting = Self.startedWaiting(previous: previous, current: current)
            .filter { isEnabled || watched.contains($0.id) }
        let finished = Self.finished(previous: previous, current: current)
            .filter { watched.contains($0.id) }
        for session in waiting + finished {
            center.add(request(for: session))
        }
    }

    static func startedWaiting(previous: [ClaudeSession], current: [ClaudeSession])
        -> [ClaudeSession]
    {
        let waiting = Set(previous.filter(\.needsAttention).map(\.id))
        return current.filter { $0.needsAttention && !waiting.contains($0.id) }
    }

    static func stoppedWaiting(previous: [ClaudeSession], current: [ClaudeSession])
        -> [ClaudeSession.ID]
    {
        let waiting = Set(current.filter(\.needsAttention).map(\.id))
        return previous.filter { $0.needsAttention && !waiting.contains($0.id) }.map(\.id)
    }

    static func finished(previous: [ClaudeSession], current: [ClaudeSession]) -> [ClaudeSession] {
        let working = Set(previous.filter { $0.state == .working }.map(\.id))
        return current.filter { $0.state == .idle && working.contains($0.id) }
    }

    /// Idle sessions that started working again, so their "Finished" notification is out of date.
    static func resumed(previous: [ClaudeSession], current: [ClaudeSession])
        -> [ClaudeSession.ID]
    {
        let idle = Set(previous.filter { $0.state == .idle }.map(\.id))
        return current.filter { $0.state == .working && idle.contains($0.id) }.map(\.id)
    }

    static func content(for session: ClaudeSession) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = shortened(session.title)
        if let folder = session.displayFolder { content.subtitle = shortened(folder) }
        content.body =
            switch session.state {
            case .waiting(let reason?): "Waiting for you: \(shortened(reason))"
            case .waiting(nil): "Waiting for you"
            default: "Finished"
            }
        content.sound = .default
        content.userInfo = [sessionKey: session.id]
        return content
    }

    static let maxTextLength = 100

    private static func shortened(_ text: String) -> String {
        text.count > maxTextLength ? text.prefix(maxTextLength - 1) + "…" : text
    }

    private func request(for session: ClaudeSession) -> UNNotificationRequest {
        // One per session: a new prompt or finish replaces the last one.
        UNNotificationRequest(
            identifier: session.id, content: Self.content(for: session), trigger: nil)
    }

    /// Picks up a change made in System Settings.
    func checkPermission() {
        guard isEnabled || !watched.isEmpty, center != nil else { return }
        updatePermission { await Self.isDenied() }
    }

    /// Off the main actor, since older SDKs don't mark the settings `Sendable`.
    nonisolated private static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            == .denied
    }

    private func requestPermission() {
        guard let center else { return }
        updatePermission {
            !((try? await center.requestAuthorization(options: [.alert, .sound])) ?? false)
        }
    }

    private func updatePermission(_ isDenied: @escaping @MainActor () async -> Bool) {
        permissionCheck?.cancel()
        permissionCheck = Task {
            let denied = await isDenied()
            if !Task.isCancelled { permissionDenied = denied }
        }
    }
}

extension SessionNotifier: UNUserNotificationCenterDelegate {
    /// Tokometer has no windows to hide a banner behind, so always show it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
            let id = response.notification.request.content.userInfo[Self.sessionKey] as? String
        else { return }
        await MainActor.run {
            if let session = sessions[id] { TerminalFocus.focus(session) }
        }
    }
}
