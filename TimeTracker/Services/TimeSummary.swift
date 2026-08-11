import Foundation

/// Total clocked time attributed to a single calendar day.
struct DaySummary: Identifiable, Hashable, Sendable {
    /// Midnight at the start of the day, in the summarising calendar's time zone.
    let date: Date
    let duration: TimeInterval

    var id: Date { date }
    var isEmpty: Bool { duration <= 0 }
}

/// Pure date-math for turning entries into per-day totals.
///
/// Everything here is deliberately free of SwiftData and SwiftUI so it can be
/// unit-tested with fixed calendars, time zones and clocks.
enum TimeSummary {
    /// The week containing `date`, running from the calendar's first weekday.
    static func week(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 24 * 3600)
    }

    /// Midnight-aligned days spanning `interval`.
    static func days(in interval: DateInterval, calendar: Calendar) -> [Date] {
        var days: [Date] = []
        var cursor = calendar.startOfDay(for: interval.start)
        while cursor < interval.end {
            days.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor), next > cursor else { break }
            cursor = next
        }
        return days
    }

    /// Per-day totals for every day of `week`, including days with no time.
    ///
    /// Entries spanning midnight are split, so each day is credited only with the
    /// time that actually elapsed within it. Open entries are counted up to `now`.
    static func dailyTotals(
        entries: [TimeEntry],
        week: DateInterval,
        calendar: Calendar,
        now: Date = .now
    ) -> [DaySummary] {
        let intervals = entries.compactMap { entry -> DateInterval? in
            let interval = entry.interval(now: now)
            return interval.duration > 0 ? interval : nil
        }

        return days(in: week, calendar: calendar).map { day in
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(24 * 3600)
            let dayInterval = DateInterval(start: day, end: dayEnd)
            let total = intervals.reduce(0.0) { sum, interval in
                sum + (dayInterval.intersection(with: interval)?.duration ?? 0)
            }
            return DaySummary(date: day, duration: total)
        }
    }

    static func total(of summaries: [DaySummary]) -> TimeInterval {
        summaries.reduce(0) { $0 + $1.duration }
    }
}

// MARK: - Formatting

extension TimeInterval {
    /// e.g. `7.25` — hours to two decimal places, the payroll-friendly form.
    var fractionalHoursText: String {
        String(format: "%.2f", (self / 3600).rounded(toPlaces: 2))
    }

    /// e.g. `7:15:09` — the live "currently clocked in" stopwatch only.
    ///
    /// Everything else reports decimal hours; there is deliberately no `hh:mm`
    /// duration format.
    var hoursMinutesSecondsText: String {
        let totalSeconds = Int(self.rounded())
        return String(
            format: "%d:%02d:%02d",
            totalSeconds / 3600,
            (totalSeconds % 3600) / 60,
            totalSeconds % 60
        )
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10.0, Double(places))
        return (self * factor).rounded() / factor
    }
}
