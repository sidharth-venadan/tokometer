import AppKit
import SwiftUI

extension Color {
    /// Marks working sessions: a green that reads clearly on light and dark backgrounds.
    static let working = adaptive(
        light: NSColor(red: 0.1, green: 0.52, blue: 0.24, alpha: 1),
        dark: NSColor(red: 0.2, green: 0.82, blue: 0.4, alpha: 1))

    /// Marks sessions that need the user: an orange that reads clearly as text on
    /// light and dark backgrounds.
    static let attention = adaptive(
        light: NSColor(red: 0.78, green: 0.36, blue: 0, alpha: 1),
        dark: NSColor(red: 1, green: 0.62, blue: 0.2, alpha: 1))

    /// An orange deep enough for white text on it, for badges.
    static let attentionFill = Color(red: 0.8, green: 0.38, blue: 0)

    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            })
    }
}

/// The Usage and Sessions tabs, filling the panel's width.
struct PanelTabs: View {
    @Binding var selection: UsagePanel.Tab
    /// Sessions that need attention, shown as a badge on the Sessions tab.
    let waitingCount: Int
    @Namespace private var namespace
    @Environment(\.colorScheme) private var colorScheme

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
            .foregroundStyle(isSelected ? .primary : .secondary)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.2) : Color.white)
                        .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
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
            .background(Capsule().fill(Color.attentionFill))
    }
}
