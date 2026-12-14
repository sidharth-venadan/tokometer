import SwiftUI

struct MenuBarLabel: View {
    /// The usage to show, or `nil` when there's no data.
    let fraction: Double?
    let showPercent: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: MeterIcon.image(size: 16, level: fraction))
            if showPercent {
                Text(fraction?.percentText ?? "–")
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Claude usage")
        .accessibilityValue(fraction?.percentText ?? "No data")
    }
}
