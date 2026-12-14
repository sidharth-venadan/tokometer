import SwiftUI

struct UsageRow: View {
    let limit: UsageLimit
    let thresholds: UsageThresholds

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.kind.title)
                    .fontWeight(.medium)
                if let subtitle = limit.kind.subtitle {
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(limit.fraction.percentText)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            UsageBar(fraction: limit.fraction, thresholds: thresholds)

            if let resetsAt = limit.resetsAt {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    HStack {
                        Text("Resets in \(resetsAt.countdown(from: context.date))")
                        Spacer()
                        Text(resetsAt.resetTime(from: context.date))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

private struct UsageBar: View {
    let fraction: Double
    let thresholds: UsageThresholds

    private var color: Color {
        if fraction >= thresholds.critical { return .red }
        if fraction >= thresholds.warning { return .orange }
        return .green
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(color)
                    .frame(width: max(proxy.size.width * fraction, fraction > 0 ? 4 : 0))
            }
        }
        .frame(height: 4)
        .animation(.smooth, value: fraction)
    }
}

extension UsageLimit.Kind {
    fileprivate var title: String {
        switch self {
        case .session: "Session"
        case .weekly: "Weekly"
        // Such as "weekly_opus" as "Weekly · Opus".
        case .other(let identifier):
            identifier.split(separator: "_").map(\.capitalized).joined(separator: " · ")
        }
    }

    fileprivate var subtitle: String? {
        switch self {
        case .session: "5-hour window"
        case .weekly: "All models"
        case .other: nil
        }
    }
}
