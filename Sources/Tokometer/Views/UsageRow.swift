import SwiftUI

struct UsageRow: View {
    let limit: UsageLimit
    let thresholds: UsageThresholds

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let pace = limit.pace(at: context.date)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(limit.title)
                        .fontWeight(.medium)
                    if let subtitle = limit.subtitle {
                        Text(subtitle)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(limit.fraction.percentText)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }

                UsageBar(fraction: limit.fraction, thresholds: thresholds, pace: pace)
                    .help(pace.map(Self.paceHelp) ?? "")

                if let resetsAt = limit.resetsAt {
                    ResetLine(resetsAt: resetsAt, now: context.date)
                }
            }
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            .accessibilityHint(pace.map(Self.paceHelp) ?? "")
        }
    }

    private static func paceHelp(_ pace: Double) -> String {
        "At an even pace, you'd have used \(pace.percentText) by now"
    }
}

/// A credit allowance or extra usage, in money rather than a percentage.
struct SpendingRow: View {
    let spending: SpendingLimit
    let thresholds: UsageThresholds

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(spending.title)
                    .fontWeight(.medium)
                Spacer()
                Text("\(money(spending.used)) of \(money(spending.limit))")
                    .fontWeight(.medium)
                    .monospacedDigit()
            }

            UsageBar(fraction: spending.fraction, thresholds: thresholds, pace: nil)

            if let resetsAt = spending.resetsAt {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    ResetLine(resetsAt: resetsAt, now: context.date)
                }
            } else if spending.kind == .extraUsage {
                Text("Monthly cap")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func money(_ amount: Double) -> String {
        amount.formatted(
            .currency(code: spending.currencyCode)
                .precision(.fractionLength(amount == amount.rounded() ? 0 : 2)))
    }
}

private struct ResetLine: View {
    let resetsAt: Date
    let now: Date

    var body: some View {
        HStack {
            Text("Resets in \(resetsAt.countdown(from: now))")
            Spacer()
            Text(resetsAt.resetTime(from: now))
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }
}

private struct UsageBar: View {
    let fraction: Double
    let thresholds: UsageThresholds
    /// Where an even pace would put the fill by now, drawn as a tick.
    let pace: Double?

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
                if let pace {
                    Capsule()
                        .fill(.primary.opacity(0.55))
                        .frame(width: 2, height: 10)
                        .offset(x: min(max(proxy.size.width * pace - 1, 0), proxy.size.width - 2))
                }
            }
        }
        .frame(height: 4)
        .animation(.smooth, value: fraction)
    }
}

extension UsageLimit {
    /// Such as "Session", "Weekly", "Weekly · Fable" or "Weekly · Opus".
    var title: String {
        switch kind {
        case .session: return "Session"
        case .weekly: return scope.map { "Weekly · \($0)" } ?? "Weekly"
        case .other(let identifier):
            let words = identifier.split(separator: "_").map(\.capitalized)
            guard let scope else { return words.joined(separator: " · ") }
            let period =
                switch window {
                case Kind.sessionWindow: "Session"
                case Kind.weeklyWindow: "Weekly"
                default: words.first ?? identifier
                }
            return "\(period) · \(scope)"
        }
    }

    fileprivate var subtitle: String? {
        switch kind {
        case .session: "5-hour window"
        case .weekly where scope == nil: "All models"
        default: nil
        }
    }
}

extension SpendingLimit {
    fileprivate var title: String {
        switch kind {
        case .allowance: "Credit allowance"
        case .extraUsage: "Extra usage"
        }
    }
}
