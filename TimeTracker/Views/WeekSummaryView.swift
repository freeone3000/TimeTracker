import SwiftUI
import SwiftData

/// Per-day totals for one week, with a CSV share action.
///
/// Takes its week as an input and builds its own `@Query` from it, so changing
/// weeks re-runs the fetch rather than filtering a full-table read in memory.
struct WeekSummaryView: View {
    @Environment(\.calendar) private var calendar
    @AppStorage(HourlyRate.storageKey) private var hourlyRate = HourlyRate.defaultValue

    private let week: DateInterval
    private let isCurrentWeek: Bool
    @Query private var entries: [TimeEntry]

    init(week: DateInterval, isCurrentWeek: Bool) {
        self.week = week
        self.isCurrentWeek = isCurrentWeek
        _entries = Query(
            filter: TimeEntry.overlapping(week),
            sort: [SortDescriptor(\TimeEntry.start, order: .forward)]
        )
    }

    var body: some View {
        // Only the live week needs to re-tick every second; past weeks are static.
        TimelineView(.periodic(from: .now, by: isCurrentWeek ? 1 : 3600)) { context in
            content(now: isCurrentWeek ? context.date : week.end)
        }
    }

    private func content(now: Date) -> some View {
        let summaries = TimeSummary.dailyTotals(entries: entries, week: week, calendar: calendar, now: now)
        let total = TimeSummary.total(of: summaries)

        return VStack(alignment: .leading, spacing: 12) {
            header(total: total, summaries: summaries)

            VStack(spacing: 0) {
                ForEach(summaries) { summary in
                    NavigationLink {
                        DayDetailView(day: summary.date)
                    } label: {
                        DaySummaryRow(summary: summary, calendar: calendar, isToday: calendar.isDateInToday(summary.date))
                    }
                    .buttonStyle(.plain)

                    if summary.id != summaries.last?.id {
                        Divider().padding(.leading, 16)
                    }
                }
            }
            .background(.background.secondary, in: .rect(cornerRadius: 16))

            VStack(spacing: 4) {
                HStack {
                    Text("Week total").font(.headline)
                    Spacer()
                    Text(total.fractionalHoursText)
                        .monospacedDigit()
                        .font(.headline)
                }

                HStack {
                    Text("Earnings").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Text(Earnings.text(Earnings.amount(for: total, hourlyRate: hourlyRate)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 16)
        }
    }

    private func header(total: TimeInterval, summaries: [DaySummary]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(weekTitle).font(.headline)
            Spacer(minLength: 8)
            HourlyRateField()
            Spacer(minLength: 8)
            ShareLink(
                item: CSVDocument(
                    text: CSVExport.csv(for: summaries, calendar: calendar, hourlyRate: hourlyRate),
                    fileName: CSVExport.fileName(for: week, calendar: calendar)
                ),
                preview: SharePreview(CSVExport.fileName(for: week, calendar: calendar))
            ) {
                Label("Export CSV", systemImage: "square.and.arrow.up")
                    .labelStyle(.iconOnly)
                    .font(.title3)
            }
            .disabled(total <= 0)
            .accessibilityLabel("Export this week as CSV")
        }
        .padding(.horizontal, 4)
    }

    private var weekTitle: String {
        let lastDay = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.end
        return week.start.formatted(.dateTime.month(.abbreviated).day())
            + " – "
            + lastDay.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// One day's row: weekday, decimal hours, hh:mm.
private struct DaySummaryRow: View {
    let summary: DaySummary
    let calendar: Calendar
    let isToday: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.date.formatted(.dateTime.weekday(.wide)))
                    .fontWeight(isToday ? .semibold : .regular)
                Text(summary.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(summary.isEmpty ? "—" : summary.duration.fractionalHoursText)
                .monospacedDigit()
                .foregroundStyle(summary.isEmpty ? .secondary : .primary)
                .frame(minWidth: 52, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            summary.isEmpty
            ? "\(summary.date.formatted(.dateTime.weekday(.wide))): no time logged"
            : "\(summary.date.formatted(.dateTime.weekday(.wide))): \(summary.duration.fractionalHoursText) hours"
        )
    }
}
