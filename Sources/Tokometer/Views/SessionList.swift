import SwiftUI

/// The running Claude Code sessions, the ones that need attention first.
struct SessionList: View {
    let sessions: [ClaudeSession]

    var body: some View {
        if sessions.isEmpty {
            ContentUnavailableView {
                Label("No Claude Sessions", systemImage: "terminal")
            } description: {
                Text("Start Claude Code in a terminal to see it here.")
            }
            .frame(maxWidth: .infinity)
        } else {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 0) {
                    ForEach(sessions) { session in
                        if session.id != sessions.first?.id { Divider() }
                        SessionRow(session: session, now: context.date)
                    }
                }
            }
        }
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
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(session.state.label)
                    .fontWeight(session.needsAttention ? .medium : .regular)
                    .foregroundStyle(session.needsAttention ? Color.attention : .primary)
                if let since = session.since {
                    Text(since.elapsed(until: now))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 8)
        .help(session.folder ?? "")
        .accessibilityElement(children: .combine)
    }
}

extension ClaudeSession {
    /// The session's name, else its folder's.
    fileprivate var title: String {
        name ?? folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Session \(pid)"
    }

    /// The folder, with the home folder shortened to "~". Hidden when it's the title.
    fileprivate var displayFolder: String? {
        guard let folder, name != nil else { return nil }
        let home = UsageReader.homeDirectory.path
        return folder.hasPrefix(home + "/") ? "~" + folder.dropFirst(home.count) : folder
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

    /// Such as "Working", "Idle" or "Input needed".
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
    /// How long since this date, such as "for 3m" or "for 2h 5m".
    fileprivate func elapsed(until now: Date) -> String {
        let interval = now.timeIntervalSince(self)
        guard interval >= 60 else { return "just now" }
        return "for " + now.countdown(from: self)
    }
}
