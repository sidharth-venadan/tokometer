import Foundation
import Observation
import UserNotifications

/// Posts a notification when a session starts waiting for the user. Off by default.
/// See specs/adr/0009-waiting-notifications.md.
@MainActor
@Observable
final class SessionNotifier: NSObject {
    var isEnabled = UserDefaults.standard.bool(forKey: Settings.notifyWhenWaiting) {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Settings.notifyWhenWaiting)
            if isEnabled {
                requestPermission()
            } else {
                permissionCheck?.cancel()
                permissionDenied = false
                center?.removeAllDeliveredNotifications()
            }
        }
    }
    /// Set when macOS won't show Tokometer's notifications.
    private(set) var permissionDenied = false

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

    /// `previous` is nil on the first read, so sessions already waiting at launch stay quiet.
    func sessionsChanged(from previous: [ClaudeSession]?, to current: [ClaudeSession]) {
        sessions = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        guard let previous, let center else { return }

        let stopped = Self.stoppedWaiting(previous: previous, current: current)
        if !stopped.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: stopped.map(\.self))
        }
        guard isEnabled else { return }
        for session in Self.startedWaiting(previous: previous, current: current) {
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

    static func content(for session: ClaudeSession) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = shortened(session.title)
        if let folder = session.displayFolder { content.subtitle = shortened(folder) }
        content.body =
            if case .waiting(let reason?) = session.state {
                "Waiting for you: \(shortened(reason))"
            } else {
                "Waiting for you"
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
        // One per session: a new prompt replaces the last one.
        UNNotificationRequest(
            identifier: session.id, content: Self.content(for: session), trigger: nil)
    }

    /// Picks up a change made in System Settings.
    func checkPermission() {
        guard isEnabled, center != nil else { return }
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
