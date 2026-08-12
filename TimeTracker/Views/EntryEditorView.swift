import SwiftUI
import SwiftData

/// Sheet for adding a new span or adjusting an existing one.
struct EntryEditorView: View {
    enum Mode {
        case add
        case edit(TimeEntry)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss

    private let mode: Mode
    private let day: Date
    /// Which project a newly added span belongs to. Editing never moves a span
    /// between projects — that would need a picker the day screen has no room for.
    private let projectID: UUID

    @State private var start: Date
    @State private var end: Date
    /// Mirrors "no end yet". Only offered when it cannot create a second open entry.
    @State private var isOpen: Bool
    /// Set once Save or Cancel has decided the outcome, so the interactive-dismiss
    /// fallback in `onDisappear` does not fire a second time.
    @State private var isResolved = false

    /// What the sheet opened with, so an interactive dismiss can tell a touched
    /// form from an untouched one.
    private let opening: (start: Date, end: Date, isOpen: Bool)

    /// - Parameter day: the day being edited, used to seed sensible defaults.
    init(mode: Mode, day: Date, projectID: UUID, calendar: Calendar = .current) {
        self.mode = mode
        self.day = day
        self.projectID = projectID
        switch mode {
        case .add:
            let defaultStart = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            opening = (defaultStart, defaultStart.addingTimeInterval(8 * 3600), false)
        case .edit(let entry):
            opening = (entry.start, entry.end ?? entry.start.addingTimeInterval(3600), entry.isOpen)
        }
        _start = State(initialValue: opening.start)
        _end = State(initialValue: opening.end)
        _isOpen = State(initialValue: opening.isOpen)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Start", selection: $start)
                    if isOpen {
                        LabeledContent("End", value: "In progress")
                    } else {
                        DatePicker("End", selection: $end, in: start...)
                    }
                } footer: {
                    if isOpen {
                        Text("This span is still running and ends when you clock out.")
                    } else {
                        Text("Duration: \(duration.fractionalHoursText) h")
                    }
                }

                if case .edit(let entry) = mode, entry.isOpen {
                    Section {
                        Toggle("Still clocked in", isOn: $isOpen)
                    } footer: {
                        Text("Turn this off to close the span at a specific time.")
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Span" : "Edit Span")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isResolved = true
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isValid)
                }
            }
            .onChange(of: start) { _, newStart in
                // Keep the pair ordered while the user drags the start forward.
                if end < newStart { end = newStart }
            }
        }
        .presentationDetents([.medium, .large])
        .onDisappear {
            // Swiping down or tapping outside keeps the work — only Cancel discards.
            // An Add sheet nobody touched is the exception: its prefilled 9-to-5 is
            // a suggestion, not a span the user asked for.
            guard !isResolved, isValid, isModified || !isAdding else { return }
            apply()
        }
    }

    private var isAdding: Bool { if case .add = mode { true } else { false } }
    private var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
    private var isValid: Bool { isOpen || end >= start }

    /// Whether the form still holds exactly what it opened with.
    private var isModified: Bool {
        start != opening.start || end != opening.end || isOpen != opening.isOpen
    }

    private func save() {
        isResolved = true
        apply()
        dismiss()
    }

    private func apply() {
        switch mode {
        case .add:
            context.insert(TimeEntry(start: start, end: end, projectID: projectID))
        case .edit(let entry):
            entry.start = start
            entry.end = isOpen ? nil : max(end, start)
        }
        try? context.save()
    }
}

#Preview {
    EntryEditorView(mode: .add, day: .now, projectID: UUID())
        .modelContainer(for: [TimeEntry.self, Project.self], inMemory: true)
}
