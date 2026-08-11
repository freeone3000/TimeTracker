import Foundation
import SwiftData

/// Clock-in / clock-out operations against a SwiftData context.
///
/// Kept separate from the views so the state machine ("at most one open entry")
/// lives in one place and is testable without any UI.
@MainActor
struct TimeClock {
    let context: ModelContext

    /// The currently open entry, or `nil` when clocked out.
    ///
    /// If duplicate open entries somehow exist, the most recent one wins and the
    /// stale ones are closed at their own start so they contribute no time.
    func openEntry() throws -> TimeEntry? {
        var descriptor = FetchDescriptor<TimeEntry>(
            predicate: TimeEntry.openPredicate,
            sortBy: TimeEntry.byStartDescending
        )
        descriptor.fetchLimit = 8
        let open = try context.fetch(descriptor)
        for stale in open.dropFirst() {
            stale.end = stale.start
        }
        return open.first
    }

    var isClockedIn: Bool {
        ((try? openEntry()) ?? nil) != nil
    }

    /// Starts a new entry. No-op (returns the existing entry) if already clocked in.
    @discardableResult
    func clockIn(at date: Date = .now) throws -> TimeEntry {
        if let existing = try openEntry() { return existing }
        let entry = TimeEntry(start: date)
        context.insert(entry)
        try context.save()
        return entry
    }

    /// Closes the open entry. No-op if not clocked in.
    ///
    /// The end is clamped to at least the start so a backwards clock cannot
    /// produce a negative span.
    @discardableResult
    func clockOut(at date: Date = .now) throws -> TimeEntry? {
        guard let entry = try openEntry() else { return nil }
        entry.end = max(date, entry.start)
        try context.save()
        return entry
    }

    /// Flips the clock and reports the state it landed in.
    @discardableResult
    func toggle(at date: Date = .now) throws -> Bool {
        if try openEntry() != nil {
            try clockOut(at: date)
            return false
        }
        try clockIn(at: date)
        return true
    }
}
