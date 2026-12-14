import SwiftUI

@main
struct TokometerApp: App {
    @State private var store = UsageStore()
    @AppStorage("showPercentInMenuBar") private var showPercent = false

    var body: some Scene {
        MenuBarExtra {
            UsagePanel(store: store, showPercent: $showPercent)
        } label: {
            MenuBarLabel(fraction: store.snapshot?.highestFraction, showPercent: showPercent)
        }
        .menuBarExtraStyle(.window)
    }
}
