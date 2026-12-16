import SwiftUI

extension Double {
    /// Rounds down, so "100%" only appears once the limit is actually reached.
    var percentText: String {
        formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down))
    }
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    /// How often countdowns and relative times in the panel update.
    static var textRefresh: Self { .periodic(from: .now, by: 30) }
}

extension Date {
    /// A short countdown to this date, such as "2h 54m", "5d 3h" or "<1m".
    func countdown(from now: Date) -> String {
        let interval = timeIntervalSince(now)
        guard interval >= 60 else { return "<1m" }
        let units: Set<Duration.UnitsFormatStyle.Unit> =
            interval >= 86_400 ? [.days, .hours] : [.hours, .minutes]
        return Duration.seconds(interval).formatted(
            .units(
                allowed: units, width: .narrow, maximumUnitCount: 2,
                fractionalPart: .hide(rounded: .down)))
    }

    /// This moment, such as "5:40 PM" today, "Fri 10:30 PM" this week,
    /// or "Dec 18, 10:30 PM" once the weekday alone would be ambiguous.
    func resetTime(from now: Date) -> String {
        if Calendar.current.isDate(self, inSameDayAs: now) {
            return formatted(date: .omitted, time: .shortened)
        }
        let style: Date.FormatStyle =
            timeIntervalSince(now) < 6 * 86_400
            ? .dateTime.weekday(.abbreviated).hour().minute()
            : .dateTime.month(.abbreviated).day().hour().minute()
        return formatted(style)
    }
}
