import SwiftUI

@main
struct TokometerApp: App {
    @State private var store = UsageStore()
    @State private var notifier: SessionNotifier
    @State private var sessions: SessionStore
    @AppStorage(Settings.showPercent) private var showPercent = false

    init() {
        let notifier = SessionNotifier()
        _notifier = State(initialValue: notifier)
        _sessions = State(initialValue: SessionStore(notifier: notifier))
    }

    var body: some Scene {
        MenuBarExtra {
            UsagePanel(
                store: store, sessions: sessions, notifier: notifier, showPercent: $showPercent)
        } label: {
            MenuBarLabel(
                fraction: store.snapshot?.highestFraction.map { ($0 * 100).rounded(.down) / 100 },
                showPercent: showPercent,
                waitingCount: sessions.waitingCount)
        }
        .menuBarExtraStyle(.window)
    }
}
