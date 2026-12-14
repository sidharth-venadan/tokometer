import AppKit

/// A menu bar gauge whose needle points at a usage level.
enum MeterIcon {
    /// Draws the gauge as a template image.
    ///
    /// - Parameters:
    ///   - size: The width and height of the image, in points.
    ///   - level: The needle position, from 0 (empty) to 1 (full), or `nil` for
    ///     no needle when there's no data.
    ///   - badge: Whether to draw a dot in the top-right corner, such as when a
    ///     session needs attention.
    static func image(size: CGFloat, level: Double?, badge: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            NSColor.black.set()
            drawGauge(size: size, level: level)
            if badge { drawBadge(size: size) }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func drawGauge(size: CGFloat, level: Double?) {
        let center = CGPoint(x: size / 2, y: size * 0.3)
        let radius = size * 0.42
        let lineWidth = size * 0.12

        let dial = NSBezierPath()
        dial.appendArc(
            withCenter: center,
            radius: radius,
            startAngle: 180,
            endAngle: 0,
            clockwise: true
        )
        dial.lineWidth = lineWidth
        dial.lineCapStyle = .round
        dial.stroke()

        guard let level else { return }
        let angle = .pi * (1 - level)
        let needleLength = radius * 0.62
        let tip = CGPoint(
            x: center.x + cos(angle) * needleLength,
            y: center.y + sin(angle) * needleLength
        )
        let needle = NSBezierPath()
        needle.move(to: center)
        needle.line(to: tip)
        needle.lineWidth = lineWidth
        needle.lineCapStyle = .round
        needle.stroke()

        let pivotRadius = size * 0.1
        let pivot = NSRect(origin: center, size: .zero)
            .insetBy(dx: -pivotRadius, dy: -pivotRadius)
        NSBezierPath(ovalIn: pivot).fill()
    }

    /// A dot in the top-right corner, with a gap cut around it so it stays
    /// distinct where it overlaps the dial.
    private static func drawBadge(size: CGFloat) {
        let radius = size * 0.19
        let center = CGPoint(x: size - radius, y: size - radius)
        let dot = NSRect(origin: center, size: .zero).insetBy(dx: -radius, dy: -radius)
        let gap = dot.insetBy(dx: -size * 0.08, dy: -size * 0.08)

        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: gap).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSBezierPath(ovalIn: dot).fill()
    }
}
