import SwiftUI

struct UsagePanel: View {
    @Bindable var store: UsageStore
    let sessions: SessionStore
    @Binding var showPercent: Bool
    @State private var refreshes = 0
    /// Opens on Sessions each time, so sessions waiting for the user are seen first.
    @State private var tab = Tab.sessions

    enum Tab {
        case usage, sessions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PanelTabs(selection: $tab, waitingCount: sessions.waitingCount)
                .padding(.bottom, 4)
            switch tab {
            case .usage:
                content
                Divider()
                settings
                staleWarning
            case .sessions:
                SessionList(sessions: sessions.sessions)
            }
            Divider()
            bottomBar
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 320)
        // The panel window is reused, so reload each time it's shown.
        .onReceive(panelDidOpen) { _ in
            tab = .sessions
            reload()
        }
    }

    private let panelDidOpen = NotificationCenter.default
        .publisher(for: NSWindow.didBecomeKeyNotification)

    /// Status on the left; Refresh and Quit on the right.
    private var bottomBar: some View {
        HStack {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(statusText(now: context.date))
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            Spacer()
            HStack(spacing: 12) {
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
        .padding(.top, 6)
    }

    /// When usage was updated, or how many sessions are running.
    private func statusText(now: Date) -> String {
        switch tab {
        case .usage:
            guard let checkedAt = store.checkedAt else { return "" }
            return usageStatus(checkedAt: checkedAt, now: now)
        case .sessions:
            let count = sessions.sessions.count
            return count == 1 ? "1 session" : "\(count) sessions"
        }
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
    private var staleWarning: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let updatedAt = store.snapshot?.updatedAt,
                context.date.timeIntervalSince(updatedAt) > 10 * 60
            {
                Label(
                    "May be out of date until Claude Code saves new numbers",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .help(
                    "Tokometer can only read the usage Claude Code saves to ~/.claude.json, which can lag behind /usage."
                )
            }
        }
    }

    private func usageStatus(checkedAt: Date, now: Date) -> String {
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
