import SwiftUI

@main
struct TokometerApp: App {
    @State private var store = UsageStore()
    @State private var sessions = SessionStore()
    @AppStorage("showPercentInMenuBar") private var showPercent = false

    var body: some Scene {
        MenuBarExtra {
            UsagePanel(store: store, sessions: sessions, showPercent: $showPercent)
        } label: {
            MenuBarLabel(
                fraction: store.snapshot?.highestFraction.map { ($0 * 100).rounded(.down) / 100 },
                showPercent: showPercent,
                waitingCount: sessions.waitingCount)
        }
        .menuBarExtraStyle(.window)
    }
}
