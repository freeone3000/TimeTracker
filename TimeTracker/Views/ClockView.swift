import SwiftUI
import SwiftData

/// Root screen: the clock in/out button plus the summary for the browsed week.
struct ClockView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar

    /// Drives the button's state. Querying (rather than caching a flag) keeps the
    /// UI honest if the store changes from anywhere else.
    @Query(filter: TimeEntry.openPredicate, sort: TimeEntry.byStartDescending)
    private var openEntries: [TimeEntry]

    /// 0 = this week, -1 = last week, and so on. Never positive.
    @State private var weekOffset = 0
    @State private var errorMessage: String?

    private var openEntry: TimeEntry? { openEntries.first }
    private var isClockedIn: Bool { openEntry != nil }

    private var week: DateInterval {
        let anchor = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now) ?? .now
        return TimeSummary.week(containing: anchor, calendar: calendar)
    }

    var body: some View {
        NavigationStack {
            // The summary is fixed-height and the button is flexible, so the button
            // soaks up whatever vertical space is left: no scrolling on a normal
            // phone. The ScrollView is the safety valve for short screens and large
            // Dynamic Type, where the content genuinely cannot fit.
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        clockButton
                        statusLine
                        WeekSummaryView(week: week, isCurrentWeek: weekOffset == 0)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .frame(minHeight: proxy.size.height)
                }
            }
            .navigationTitle("Time Tracker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        step(-1)
                    } label: {
                        Label("Previous week", systemImage: "chevron.left")
                    }
                    .accessibilityHint("Show the previous week's summary")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        step(1)
                    } label: {
                        Label("Next week", systemImage: "chevron.right")
                    }
                    .disabled(weekOffset >= 0)
                    .accessibilityHint("Show the next week's summary")
                }
            }
            .alert("Something went wrong", isPresented: showingError) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Pieces

    private var clockButton: some View {
        Button(action: toggleClock) {
            VStack(spacing: 6) {
                Image(systemName: isClockedIn ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 44, weight: .semibold))
                Text(isClockedIn ? "CLOCK OUT" : "CLOCK IN")
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            // The button is the only flexible element in the stack, so it gives up
            // whatever the full-size summary needs rather than the rows shrinking.
            // The cap keeps it from ballooning on an iPad.
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: 240)
            .foregroundStyle(.white)
            .background(isClockedIn ? Color.red : Color.green, in: .rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .contentShape(.rect(cornerRadius: 24))
        .sensoryFeedback(.impact, trigger: isClockedIn)
        .animation(.snappy, value: isClockedIn)
        .accessibilityLabel(isClockedIn ? "Clock out" : "Clock in")
    }

    /// Fixed height so clocking in or out does not resize the button underneath it.
    private var statusLine: some View {
        Group {
            if let openEntry {
                // Ticks once a second so the running total stays live.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 2) {
                        Text(openEntry.duration(now: context.date).hoursMinutesSecondsText)
                            .font(.system(.title, design: .monospaced, weight: .semibold))
                            .contentTransition(.numericText())
                        Text("Since \(openEntry.start.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Not clocked in")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 52)
    }

    // MARK: - Actions

    private var showingError: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func step(_ delta: Int) {
        withAnimation(.snappy) {
            weekOffset = min(0, weekOffset + delta)
        }
    }

    private func toggleClock() {
        do {
            try TimeClock(context: context).toggle()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ClockView()
        .modelContainer(for: TimeEntry.self, inMemory: true)
}
