import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Builds the CSV rendering of a week's per-day summary.
enum CSVExport {
    static let header = ["Date", "Weekday", "Hours (Decimal)", "Earnings"]

    /// RFC 4180 style CSV: CRLF line endings, quoted fields, ISO-8601 dates.
    ///
    /// Dates are emitted as `yyyy-MM-dd` and weekday names in the given locale,
    /// which keeps the file sortable in a spreadsheet while staying readable.
    /// Earnings are unformatted numbers so a spreadsheet reads them as such.
    static func csv(
        for summaries: [DaySummary],
        calendar: Calendar,
        hourlyRate: Double,
        locale: Locale = .current
    ) -> String {
        let isoDay = DateFormatter()
        isoDay.calendar = calendar
        isoDay.timeZone = calendar.timeZone
        isoDay.locale = Locale(identifier: "en_US_POSIX")
        isoDay.dateFormat = "yyyy-MM-dd"

        let weekday = DateFormatter()
        weekday.calendar = calendar
        weekday.timeZone = calendar.timeZone
        weekday.locale = locale
        weekday.setLocalizedDateFormatFromTemplate("EEEE")

        var rows = [header]
        for summary in summaries {
            rows.append([
                isoDay.string(from: summary.date),
                weekday.string(from: summary.date),
                summary.duration.fractionalHoursText,
                Earnings.csvText(Earnings.amount(for: summary.duration, hourlyRate: hourlyRate)),
            ])
        }
        let total = TimeSummary.total(of: summaries)
        rows.append([
            "Total",
            "",
            total.fractionalHoursText,
            Earnings.csvText(Earnings.amount(for: total, hourlyRate: hourlyRate)),
        ])

        return rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// `yyyy-MM-dd` of the week's first day, for the exported file name.
    static func fileName(for week: DateInterval, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "timesheet-week-of-\(formatter.string(from: week.start)).csv"
    }

    /// Quote a field only when it needs it, doubling any embedded quotes.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

/// A CSV payload the share sheet can hand to Mail, Files, Messages, etc.
struct CSVDocument: Transferable, Sendable {
    let text: String
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { document in
            Data(document.text.utf8)
        }
        .suggestedFileName { $0.fileName }
    }
}
