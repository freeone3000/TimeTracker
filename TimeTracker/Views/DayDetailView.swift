import SwiftUI
import SwiftData

/// Every span of one project touching one day, with add / edit / delete.
struct DayDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar

    private let day: Date
    private let dayInterval: DateInterval
    private let projectID: UUID
    @Query private var entries: [TimeEntry]

    @State private var editing: TimeEntry?
    @State private var isAdding = false

    init(day: Date, projectID: UUID, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        self.day = start
        self.dayInterval = DateInterval(start: start, end: end)
        self.projectID = projectID
        _entries = Query(
            filter: TimeEntry.overlapping(DateInterval(start: start, end: end), project: projectID),
            sort: [SortDescriptor(\TimeEntry.start, order: .forward)]
        )
    }

    var body: some View {
        List {
            Section {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No time logged",
                        systemImage: "clock.badge.questionmark",
                        description: Text("Add a span with the + button.")
                    )
                } else {
                    ForEach(entries) { entry in
                        Button {
                            editing = entry
                        } label: {
                            EntryRow(entry: entry, dayInterval: dayInterval, calendar: calendar)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: delete)
                }
            } footer: {
                if !entries.isEmpty {
                    Text("Counted toward this day: \(dayTotal.fractionalHoursText) h")
                }
            }
        }
        .navigationTitle(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isAdding = true
                } label: {
                    Label("Add span", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editing) { entry in
            EntryEditorView(mode: .edit(entry), day: day, projectID: projectID)
        }
        .sheet(isPresented: $isAdding) {
            EntryEditorView(mode: .add, day: day, projectID: projectID)
        }
    }

    /// Time actually inside this day — an overnight span contributes only its slice.
    private var dayTotal: TimeInterval {
        TimeSummary.dailyTotals(entries: entries, week: dayInterval, calendar: calendar)
            .reduce(0) { $0 + $1.duration }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets { context.delete(entries[index]) }
        try? context.save()
    }
}

/// A single span: start–end, duration, and whether it spills outside the day.
private struct EntryRow: View {
    let entry: TimeEntry
    let dayInterval: DateInterval
    let calendar: Calendar

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(timeText(entry.start)) – \(entry.end.map(timeText) ?? "now")")
                    .font(.body.monospacedDigit())
                if let note = spillNote {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                } else if entry.isOpen {
                    Text("In progress").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            Text("\(entry.duration().fractionalHoursText) h")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
    }

    private func timeText(_ date: Date) -> String {
        let sameDay = calendar.isDate(date, inSameDayAs: dayInterval.start)
        return sameDay
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    private var spillNote: String? {
        let interval = entry.interval()
        guard interval.start < dayInterval.start || interval.end > dayInterval.end else { return nil }
        let inDay = dayInterval.intersection(with: interval)?.duration ?? 0
        return "Crosses midnight · \(inDay.fractionalHoursText) h on this day"
    }
}
