import AppKit

@MainActor
enum MeterIcon {
    private struct Key: Hashable {
        let size: CGFloat
        let level: Double?
        let badge: Bool
    }

    /// Holds at most one image per whole percent, with and without the badge.
    private static var cache: [Key: NSImage] = [:]

    /// `level` runs from 0 to 1; `nil` draws no needle.
    static func image(size: CGFloat, level: Double?, badge: Bool = false) -> NSImage {
        let key = Key(
            size: size, level: level.map { ($0 * 100).rounded(.down) / 100 }, badge: badge)
        if let cached = cache[key] { return cached }
        let image = draw(size: size, level: key.level, badge: badge)
        cache[key] = image
        return image
    }

    private static func draw(size: CGFloat, level: Double?, badge: Bool) -> NSImage {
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

    /// The gap keeps the dot distinct where it overlaps the dial.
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
