import Foundation
import Testing
@testable import TimeTracker

/// A fixed, timezone-stable calendar so tests never depend on the runner's locale.
private var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2 // Monday
    return calendar
}

private func date(_ string: String) throws -> Date {
    let formatter = DateFormatter()
    formatter.calendar = utcCalendar
    formatter.timeZone = utcCalendar.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return try #require(formatter.date(from: string))
}

@Suite("Daily totals")
struct DailyTotalsTests {
    @Test("A week always has seven days, even with no entries")
    func emptyWeek() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        let summaries = TimeSummary.dailyTotals(entries: [], week: week, calendar: utcCalendar)

        #expect(summaries.count == 7)
        #expect(summaries.allSatisfy { $0.isEmpty })
        #expect(summaries.first?.date == (try date("2026-08-10 00:00")))
    }

    @Test("Closed entries land on their own day")
    func singleDay() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        let entry = TimeEntry(start: try date("2026-08-12 09:00"), end: try date("2026-08-12 17:30"))

        let summaries = TimeSummary.dailyTotals(entries: [entry], week: week, calendar: utcCalendar)
        let wednesday = try #require(summaries.first { $0.date == (try? date("2026-08-12 00:00")) })

        #expect(wednesday.duration == 8.5 * 3600)
        #expect(TimeSummary.total(of: summaries) == 8.5 * 3600)
    }

    @Test("Overnight entries are split at midnight")
    func overnightSplit() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        let entry = TimeEntry(start: try date("2026-08-12 22:00"), end: try date("2026-08-13 02:30"))

        let summaries = TimeSummary.dailyTotals(entries: [entry], week: week, calendar: utcCalendar)
        let wednesday = try #require(summaries.first { $0.date == (try? date("2026-08-12 00:00")) })
        let thursday = try #require(summaries.first { $0.date == (try? date("2026-08-13 00:00")) })

        #expect(wednesday.duration == 2 * 3600)
        #expect(thursday.duration == 2.5 * 3600)
    }

    @Test("Only the part of an entry inside the week counts")
    func clampedToWeek() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        // Starts on the Sunday before the (Monday-first) week begins.
        let entry = TimeEntry(start: try date("2026-08-09 23:00"), end: try date("2026-08-10 03:00"))

        let summaries = TimeSummary.dailyTotals(entries: [entry], week: week, calendar: utcCalendar)

        #expect(TimeSummary.total(of: summaries) == 3 * 3600)
    }

    @Test("Open entries accrue up to the supplied clock")
    func openEntryUsesNow() throws {
        let now = try date("2026-08-12 12:00")
        let week = TimeSummary.week(containing: now, calendar: utcCalendar)
        let entry = TimeEntry(start: try date("2026-08-12 09:00"))

        let summaries = TimeSummary.dailyTotals(entries: [entry], week: week, calendar: utcCalendar, now: now)

        #expect(TimeSummary.total(of: summaries) == 3 * 3600)
    }

    @Test("An end before the start contributes nothing rather than negative time")
    func negativeSpanIsClamped() throws {
        let entry = TimeEntry(start: try date("2026-08-12 17:00"), end: try date("2026-08-12 09:00"))
        #expect(entry.duration() == 0)
    }
}

@Suite("Duration formatting")
struct FormattingTests {
    // Explicitly typed: the type checker struggles to infer a heterogeneous tuple array.
    // `nonisolated` because the @Test macro reads the arguments outside the main actor.
    nonisolated static let cases: [(seconds: TimeInterval, decimal: String)] = [
        (8.5 * 3600, "8.50"),
        (0, "0.00"),
        (3600 + 59 * 60 + 40, "1.99"), // cent precision, not rounded up to 2.00
        (25 * 3600 + 15 * 60, "25.25"),
    ]

    @Test(arguments: cases)
    func formats(seconds: TimeInterval, decimal: String) {
        #expect(seconds.fractionalHoursText == decimal)
    }

    @Test("Seconds readout is zero padded")
    func secondsReadout() {
        #expect((3600.0 + 125).hoursMinutesSecondsText == "1:02:05")
    }
}

@Suite("CSV export")
struct CSVExportTests {
    @Test("Header, one row per day, and a total row")
    func shape() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        let entry = TimeEntry(start: try date("2026-08-12 09:00"), end: try date("2026-08-12 17:30"))
        let summaries = TimeSummary.dailyTotals(entries: [entry], week: week, calendar: utcCalendar)

        let csv = CSVExport.csv(
            for: summaries,
            calendar: utcCalendar,
            locale: Locale(identifier: "en_US")
        )
        let lines = csv.components(separatedBy: "\r\n").dropLast() // trailing terminator

        #expect(lines.count == 9)
        #expect(lines.first == "Date,Weekday,Hours (Decimal)")
        #expect(lines.contains("2026-08-12,Wednesday,8.50"))
        #expect(lines.contains("2026-08-10,Monday,0.00"))
        #expect(lines.last == "Total,,8.50")
    }

    @Test("Fields containing separators are quoted")
    func escaping() {
        #expect(CSVExport.escape("plain") == "plain")
        #expect(CSVExport.escape("a,b") == "\"a,b\"")
        #expect(CSVExport.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
    }

    @Test("File name is derived from the first day of the week")
    func fileName() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        #expect(CSVExport.fileName(for: week, calendar: utcCalendar) == "timesheet-week-of-2026-08-10.csv")
    }

    @Test("File name carries the project so exports of one week do not collide")
    func fileNameIncludesProject() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        #expect(
            CSVExport.fileName(for: week, calendar: utcCalendar, project: "Acme Corp")
            == "timesheet-acme-corp-week-of-2026-08-10.csv"
        )
    }

    @Test("Project slugs stay filesystem safe", arguments: [
        ("Acme Corp", "acme-corp"),
        ("Client / Retainer", "client-retainer"),
        ("  spaced  out  ", "spaced-out"),
        ("Ünïcode 42", "ünïcode-42"),
        ("🚀", ""),
    ])
    func slugs(input: String, expected: String) {
        #expect(CSVExport.slug(input) == expected)
    }

    @Test("A project that slugs away entirely falls back to the plain name")
    func unnameableProject() throws {
        let week = TimeSummary.week(containing: try date("2026-08-12 10:00"), calendar: utcCalendar)
        #expect(
            CSVExport.fileName(for: week, calendar: utcCalendar, project: "🚀")
            == "timesheet-week-of-2026-08-10.csv"
        )
    }
}
