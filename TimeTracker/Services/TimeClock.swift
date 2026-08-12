import Foundation
import SwiftData

/// Clock-in / clock-out operations against a SwiftData context.
///
/// Kept separate from the views so the state machine ("at most one open entry")
/// lives in one place and is testable without any UI.
///
/// Projects do not relax that invariant: the clock is a single physical punch
/// card, so clocking in on one project closes any span running on another.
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

    func isClockedIn(on project: UUID) -> Bool {
        ((try? openEntry(for: project)) ?? nil) != nil
    }

    /// The open entry only when it belongs to `project`.
    func openEntry(for project: UUID) throws -> TimeEntry? {
        guard let open = try openEntry(), open.projectID == project else { return nil }
        return open
    }

    /// Starts a new entry on `project`.
    ///
    /// Already clocked in on that project: no-op, returning the running entry.
    /// Clocked in on a *different* project: that span is closed at `date` first,
    /// so switching projects hands the clock over rather than double-counting.
    @discardableResult
    func clockIn(project: UUID, at date: Date = .now) throws -> TimeEntry {
        if let existing = try openEntry() {
            if existing.projectID == project { return existing }
            existing.end = max(date, existing.start)
        }
        let entry = TimeEntry(start: date, projectID: project)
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

    /// Flips the clock for `project` and reports the state it landed in.
    ///
    /// A span running on another project counts as clocked *out* here, so the
    /// toggle starts this project's clock (and stops the other one).
    @discardableResult
    func toggle(project: UUID, at date: Date = .now) throws -> Bool {
        if try openEntry(for: project) != nil {
            try clockOut(at: date)
            return false
        }
        try clockIn(project: project, at: date)
        return true
    }
}
