import SwiftUI

struct SessionList: View {
    let sessions: [ClaudeSession]
    let notifier: SessionNotifier
    /// Past this many rows the list scrolls, so the panel stays on screen.
    static let visibleRows = 6
    @State private var rowHeights: [ClaudeSession.ID: CGFloat] = [:]

    var body: some View {
        if sessions.isEmpty {
            ContentUnavailableView {
                Label("No Claude Sessions", systemImage: "terminal")
            } description: {
                Text("Start Claude Code in a terminal to see it here.")
            }
            .frame(maxWidth: .infinity)
        } else {
            TimelineView(.textRefresh) { context in
                if sessions.count > Self.visibleRows {
                    ScrollView {
                        rows(now: context.date)
                            .padding(.horizontal, 6)
                    }
                    .padding(.horizontal, -6)
                    .frame(height: visibleHeight)
                } else {
                    rows(now: context.date)
                }
            }
        }
    }

    private func rows(now: Date) -> some View {
        VStack(spacing: 0) {
            ForEach(sessions) { session in
                VStack(spacing: 0) {
                    if session.id != sessions.first?.id { Divider() }
                    Button {
                        TerminalFocus.focus(session)
                    } label: {
                        SessionRow(session: session, now: now)
                    }
                    .buttonStyle(SessionRowStyle())
                    .accessibilityHint("Shows the session in its terminal")
                    .help("Show in terminal")
                    // Over the row, not in it, so a click on the bell doesn't also jump.
                    .overlay(alignment: .trailing) {
                        BellButton(session: session, notifier: notifier)
                            .padding(
                                .trailing, SessionRowButton.iconSize + SessionRowButton.spacing)
                    }
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    rowHeights[session.id] = $0
                }
            }
        }
        .onChange(of: sessions.map(\.id)) { _, ids in
            rowHeights = rowHeights.filter { ids.contains($0.key) }
        }
    }

    /// Shows half of the next row, so it's clear there's more.
    private var visibleHeight: CGFloat {
        let heights = sessions.prefix(Self.visibleRows + 1).map { rowHeights[$0.id] ?? 60 }
        return heights.dropLast().reduce(0, +) + (heights.last ?? 0) / 2
    }
}

private struct SessionRow: View {
    let session: ClaudeSession
    let now: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(session.state.color)
                .frame(width: 8, height: 8)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }

            VStack(alignment: .leading, spacing: 2) {
                Text(session.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let folder = session.displayFolder {
                    Text(folder)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                statusLine
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// The whole row is the button; the trailing icon only shows that it can be clicked.
extension SessionRow {
    /// One `Text`, so the separator sits evenly on a shared baseline.
    fileprivate var statusLine: Text {
        var state = Text(session.state.label)
        if session.needsAttention {
            state = state.fontWeight(.medium).foregroundStyle(Color.attention)
        }
        guard let since = session.since else { return state }
        return state + Text(" · ") + Text(since.elapsed(until: now)).monospacedDigit()
    }
}

private struct SessionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionRowButton(configuration: configuration)
    }
}

private struct SessionRowButton: View {
    static let iconSize: CGFloat = 24
    static let spacing: CGFloat = 10
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Self.spacing) {
            configuration.label
            // Room for the bell, which sits over the row.
            Color.clear.frame(width: Self.iconSize, height: Self.iconSize)
            Image(systemName: "arrow.up.forward.app")
                .font(.body.weight(isHovered ? .semibold : .regular))
                .foregroundStyle(isHovered ? .secondary : .tertiary)
                .frame(width: Self.iconSize, height: Self.iconSize)
                .background(
                    Circle().fill(.quaternary.opacity(isHovered ? 1 : 0.5))
                )
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary.opacity(configuration.isPressed ? 1 : isHovered ? 0.6 : 0))
        )
        .padding(.horizontal, -6)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .focusEffectDisabled()
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

/// Notifies when the session finishes or starts waiting. See specs/adr/0011-watch-a-session.md.
private struct BellButton: View {
    let session: ClaudeSession
    let notifier: SessionNotifier
    @State private var isHovered = false

    var body: some View {
        let isOn = notifier.isWatching(session)
        let isBlocked = isOn && notifier.permissionDenied
        Button {
            notifier.toggleWatching(session)
        } label: {
            Image(systemName: isBlocked ? "bell.slash.fill" : isOn ? "bell.fill" : "bell")
                .font(.body.weight(isHovered ? .semibold : .regular))
                .foregroundStyle(
                    isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(isHovered ? .secondary : .tertiary)
                )
                .frame(width: SessionRowButton.iconSize, height: SessionRowButton.iconSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .focusEffectDisabled()
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .accessibilityLabel("Notify when finished")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .help(
            isBlocked
                ? "Notifications are off for Tokometer. Allow them in System Settings → Notifications → Tokometer."
                : isOn
                    ? "Stop notifying for this session"
                    : "Notify when this session finishes or needs you")
    }
}

extension ClaudeSession.State {
    fileprivate var color: Color {
        switch self {
        case .waiting: .attention
        case .working: .working
        case .idle, .other: .secondary
        }
    }

    fileprivate var label: String {
        switch self {
        case .working: return "Working"
        case .idle: return "Idle"
        case .waiting(let reason?): return reason.prefix(1).uppercased() + reason.dropFirst()
        case .waiting(nil): return "Needs you"
        case .other(let status): return status.capitalized
        }
    }
}

extension Date {
    fileprivate func elapsed(until now: Date) -> String {
        let interval = now.timeIntervalSince(self)
        guard interval >= 60 else { return "just now" }
        return "for " + now.countdown(from: self)
    }
}
