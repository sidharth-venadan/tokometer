import SwiftUI

struct MenuBarLabel: View {
    let fraction: Double?
    let showPercent: Bool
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
