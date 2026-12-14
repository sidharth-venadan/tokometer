import SwiftUI

extension Color {
    /// Tokometer's accent: a green deep enough for white text on it.
    static let tokometerGreen = Color(red: 0.16, green: 0.55, blue: 0.29)
}

/// The Usage and Sessions tabs, filling the panel's width.
struct PanelTabs: View {
    @Binding var selection: UsagePanel.Tab
    /// Sessions that need attention, shown as a badge on the Sessions tab.
    let waitingCount: Int
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            tab(.usage, title: "Usage")
            tab(.sessions, title: "Sessions", badge: waitingCount)
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.7)))
    }

    private func tab(_ tab: UsagePanel.Tab, title: String, badge: Int = 0) -> some View {
        let isSelected = selection == tab
        return Button {
            withAnimation(.snappy(duration: 0.2)) { selection = tab }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .fontWeight(isSelected ? .semibold : .regular)
                if badge > 0 { CountBadge(count: badge) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.tint)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) need you" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A number in an orange capsule, such as the count of sessions waiting.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count, format: .number)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 16, minHeight: 16)
            .background(Capsule().fill(.orange))
    }
}
