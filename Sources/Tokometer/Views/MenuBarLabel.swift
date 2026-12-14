import SwiftUI

struct MenuBarLabel: View {
    /// The usage to show, or `nil` when there's no data.
    let fraction: Double?
    let showPercent: Bool
    /// How many Claude Code sessions need attention.
    var waitingCount = 0

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: MeterIcon.image(size: 16, level: fraction, badge: waitingCount > 0))
            if showPercent {
                Text(fraction?.percentText ?? "–")
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Claude usage")
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        let usage = fraction?.percentText ?? "No data"
        switch waitingCount {
        case 0: return usage
        case 1: return "\(usage), 1 session needs you"
        default: return "\(usage), \(waitingCount) sessions need you"
        }
    }
}
