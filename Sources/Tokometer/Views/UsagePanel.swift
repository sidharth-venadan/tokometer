import SwiftUI

struct UsagePanel: View {
    @Bindable var store: UsageStore
    let sessions: SessionStore
    @Binding var showPercent: Bool
    @State private var refreshes = 0
    /// Opens on Sessions each time, so sessions waiting for the user are seen first.
    @State private var tab = Tab.sessions
    @State private var window: ObjectIdentifier?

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
        .background(WindowReader { window = $0.map(ObjectIdentifier.init) })
        // The panel window is reused, so reload each time it's shown.
        .onReceive(panelDidOpen) { notification in
            guard let window,
                (notification.object as AnyObject?).map(ObjectIdentifier.init) == window
            else { return }
            tab = .sessions
            reload()
            sessions.notifier.checkPermission()
        }
    }

    private let panelDidOpen = NotificationCenter.default
        .publisher(for: NSWindow.didBecomeKeyNotification)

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
                    store.refresh(force: true)
                    sessions.reload()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .rotationEffect(.degrees(360 * Double(refreshes)))
                        .animation(.easeInOut(duration: 0.6), value: refreshes)
                }
                .help("Fetch the latest usage from Claude Code")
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
        store.refresh()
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
            setting(
                "Notify when a session needs you",
                detail: "Click the notification to go to its tab",
                isOn: Bindable(sessions.notifier).isEnabled)
            if sessions.notifier.isEnabled, sessions.notifier.permissionDenied {
                warning(
                    "Notifications are off for Tokometer",
                    help: "Allow them in System Settings → Notifications → Tokometer.")
            }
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
            if let error = store.refreshError, !store.isRefreshing {
                warning(error.message, help: error.help)
            } else if let updatedAt = store.snapshot?.updatedAt,
                context.date.timeIntervalSince(updatedAt) > 10 * 60, !store.isRefreshing
            {
                warning(
                    "May be out of date",
                    help: "Click Refresh to have Claude Code fetch the latest numbers.")
            }
        }
    }

    private func warning(_ text: String, help: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
            .help(help)
    }

    private func usageStatus(checkedAt: Date, now: Date) -> String {
        if store.isRefreshing { return "Updating…" }
        let checked =
            now.timeIntervalSince(checkedAt) < 60
            ? "just now" : checkedAt.formatted(.relative(presentation: .named))
        guard let updatedAt = store.snapshot?.updatedAt else { return "Checked \(checked)" }
        let updated = updatedAt.formatted(.relative(presentation: .named))
        return "Updated \(updated) · Checked \(checked)"
    }
}

/// Reports the window a view is in.
private struct WindowReader: NSViewRepresentable {
    let onChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView { View(onChange: onChange) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class View: NSView {
        let onChange: (NSWindow?) -> Void

        init(onChange: @escaping (NSWindow?) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Not during SwiftUI's own update of the view.
            DispatchQueue.main.async { [weak self] in self?.onChange(self?.window) }
        }
    }
}

extension UsageReaderError {
    fileprivate var title: String {
        switch self {
        case .configNotFound: "Claude Code Not Found"
        case .configUnreadable: "Can't Read Claude Code's Settings"
        case .noUsageData: "No Usage Yet"
        }
    }

    fileprivate var message: String {
        switch self {
        case .configNotFound: "Install Claude Code and sign in with a Claude subscription."
        case .configUnreadable:
            "Tokometer couldn't open ~/.claude.json. Check that you can read it."
        case .noUsageData: "Sign in to Claude Code with a Claude subscription, then refresh."
        }
    }
}

extension UsageRefreshError {
    fileprivate var message: String {
        switch self {
        case .claudeNotFound: "Can't find Claude Code to update usage"
        case .couldNotLaunch, .failed, .timedOut: "Claude Code couldn't update usage"
        }
    }

    fileprivate var help: String {
        switch self {
        case .claudeNotFound:
            "Tokometer runs `claude -p /usage` to update the numbers. Install Claude Code, or link claude into ~/.local/bin."
        case .couldNotLaunch:
            "Tokometer found claude but couldn't start it. Check that it runs in a terminal."
        case .failed(let status):
            "`claude -p /usage` exited with status \(status). Check that Claude Code is signed in."
        case .timedOut:
            "`claude -p /usage` took longer than \(UsageRefresher.defaultTimeout.components.seconds) seconds."
        }
    }
}
