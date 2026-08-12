import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Builds the CSV rendering of a week's per-day summary.
enum CSVExport {
    static let header = ["Date", "Weekday", "Hours (Decimal)"]

    /// RFC 4180 style CSV: CRLF line endings, quoted fields, ISO-8601 dates.
    ///
    /// Dates are emitted as `yyyy-MM-dd` and weekday names in the given locale,
    /// which keeps the file sortable in a spreadsheet while staying readable.
    /// The project is named in the file name, not in a column: every row of one
    /// export belongs to the same project, so a column would just repeat itself.
    static func csv(
        for summaries: [DaySummary],
        calendar: Calendar,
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
            ])
        }
        rows.append([
            "Total",
            "",
            TimeSummary.total(of: summaries).fractionalHoursText,
        ])

        return rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// The project slug plus `yyyy-MM-dd` of the week's first day.
    ///
    /// The project is part of the name so two exports of the same week land in
    /// Files as distinct documents instead of overwriting each other.
    static func fileName(for week: DateInterval, calendar: Calendar, project: String? = nil) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        let slug = project.map(self.slug) ?? ""
        let name = slug.isEmpty ? "timesheet" : "timesheet-\(slug)"
        return "\(name)-week-of-\(formatter.string(from: week.start)).csv"
    }

    /// Lowercased, hyphen-separated, filesystem-safe form of a project name.
    ///
    /// Anything that is not a letter or digit becomes a separator, so names with
    /// slashes, colons or emoji cannot produce an unusable file name.
    static func slug(_ project: String) -> String {
        let parts = project.lowercased().split { !$0.isLetter && !$0.isNumber }
        // Truncating can leave a dangling separator, e.g. "…-week-week-of-".
        return String(parts.joined(separator: "-").prefix(40))
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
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
