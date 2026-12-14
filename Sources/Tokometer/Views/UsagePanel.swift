import SwiftUI

struct UsagePanel: View {
    @Bindable var store: UsageStore
    let sessions: SessionStore
    @Binding var showPercent: Bool
    @State private var refreshes = 0
    @AppStorage("panelTab") private var tab = Tab.usage

    enum Tab: String {
        case usage, sessions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            switch tab {
            case .usage: content
            case .sessions: SessionList(sessions: sessions.sessions)
            }
            Divider()
            settings
            if tab == .usage { footer }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 320)
        // The panel window is reused, so reload each time it's shown.
        .onReceive(panelDidOpen) { _ in reload() }
    }

    private let panelDidOpen = NotificationCenter.default
        .publisher(for: NSWindow.didBecomeKeyNotification)

    private var header: some View {
        HStack {
            Picker("View", selection: $tab) {
                Text("Usage").tag(Tab.usage)
                Text(sessionsTabTitle).tag(Tab.sessions)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Spacer()
            HStack(spacing: 10) {
                Button {
                    refreshes += 1
                    reload()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .rotationEffect(.degrees(360 * Double(refreshes)))
                        .animation(.easeInOut(duration: 0.6), value: refreshes)
                }
                .help("Refresh")
                .keyboardShortcut("r")

                Button("Quit Tokometer", systemImage: "power") {
                    NSApp.terminate(nil)
                }
                .help("Quit Tokometer")
                .keyboardShortcut("q")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
    }

    /// Such as "Sessions" or, when two need attention, "Sessions · 2".
    private var sessionsTabTitle: String {
        sessions.waitingCount > 0 ? "Sessions · \(sessions.waitingCount)" : "Sessions"
    }

    private func reload() {
        store.reload()
        sessions.reload()
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = store.snapshot {
            VStack(spacing: 0) {
                ForEach(snapshot.limits) { limit in
                    if limit.id != snapshot.limits.first?.id { Divider() }
                    UsageRow(limit: limit, thresholds: snapshot.thresholds)
                }
                ForEach(snapshot.spending) { spending in
                    Divider()
                    SpendingRow(spending: spending, thresholds: snapshot.thresholds)
                }
            }
        } else if let error = store.error {
            ContentUnavailableView {
                Label(error.title, systemImage: "gauge.with.dots.needle.0percent")
            } description: {
                Text(error.message)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var settings: some View {
        VStack(spacing: 8) {
            setting(
                "Show percentage", detail: "Next to the menu bar icon",
                isOn: $showPercent)
            setting(
                "Live updates", detail: "Refresh every minute, not only when opened",
                isOn: $store.liveUpdates)
        }
        .padding(.vertical, 10)
    }

    private func setting(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    @ViewBuilder
    private var footer: some View {
        if let checkedAt = store.checkedAt {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let updatedAt = store.snapshot?.updatedAt
                let isStale =
                    updatedAt.map { context.date.timeIntervalSince($0) > 10 * 60 } ?? false
                VStack(spacing: 2) {
                    Text(footerText(checkedAt: checkedAt, now: context.date))
                    if isStale {
                        Label(
                            "May be out of date until Claude Code saves new numbers",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(.orange)
                        .help(
                            "Tokometer can only read the usage Claude Code saves to ~/.claude.json, which can lag behind /usage."
                        )
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity)
        }
    }

    private func footerText(checkedAt: Date, now: Date) -> String {
        let checked =
            now.timeIntervalSince(checkedAt) < 60
            ? "just now" : checkedAt.formatted(.relative(presentation: .named))
        guard let updatedAt = store.snapshot?.updatedAt else { return "Checked \(checked)" }
        let updated = updatedAt.formatted(.relative(presentation: .named))
        return "Updated \(updated) · Checked \(checked)"
    }
}

extension UsageReaderError {
    fileprivate var title: String {
        switch self {
        case .configNotFound: "Claude Code Not Found"
        case .configIsSymlink: "Can't Follow a Symlink"
        case .noUsageData: "No Usage Yet"
        }
    }

    fileprivate var message: String {
        switch self {
        case .configNotFound: "Install Claude Code and sign in with a Claude subscription."
        case .configIsSymlink:
            "~/.claude.json is a symlink. The sandbox lets Tokometer read only the real file there."
        case .noUsageData: "Send a message in Claude Code, then check back."
        }
    }
}
