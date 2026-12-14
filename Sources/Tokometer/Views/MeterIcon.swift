import AppKit

/// A menu bar gauge whose needle points at a usage level.
enum MeterIcon {
    /// Draws the gauge as a template image.
    ///
    /// - Parameters:
    ///   - size: The width and height of the image, in points.
    ///   - level: The needle position, from 0 (empty) to 1 (full), or `nil` for
    ///     no needle when there's no data.
    static func image(size: CGFloat, level: Double?) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let center = CGPoint(x: size / 2, y: size * 0.3)
            let radius = size * 0.42
            let lineWidth = size * 0.12
            NSColor.black.set()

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

            guard let level else { return true }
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
            return true
        }
        image.isTemplate = true
        return image
    }
}
