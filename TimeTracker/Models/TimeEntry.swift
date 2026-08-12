import Foundation
import SwiftData

/// A single span of clocked-in time.
///
/// An entry with a `nil` `end` is *open*: the user is currently clocked in.
/// At most one open entry is expected to exist at a time; see `TimeClock`.
@Model
final class TimeEntry {
    /// Stable identity used for CSV export and de-duplication.
    var id: UUID
    /// Moment the user clocked in.
    var start: Date
    /// Moment the user clocked out, or `nil` while still clocked in.
    var end: Date?
    /// The `Project.id` this span belongs to.
    ///
    /// A plain scalar rather than a SwiftData relationship: every query in the app
    /// is scoped by project, and `entry.project?.id == target` is exactly the kind
    /// of expression SwiftData can refuse to translate at fetch time. Optional so
    /// stores written before projects existed migrate without a mapping model;
    /// `ProjectStore.bootstrap()` adopts those orphans on launch.
    var projectID: UUID?

    init(id: UUID = UUID(), start: Date, end: Date? = nil, projectID: UUID? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.projectID = projectID
    }

    var isOpen: Bool { end == nil }

    /// Length of the entry, treating an open entry as running until `now`.
    ///
    /// Never negative, so clock skew or manual edits cannot corrupt totals.
    func duration(now: Date = .now) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start))
    }

    /// The half-open interval this entry covers, clamped so it is always valid.
    func interval(now: Date = .now) -> DateInterval {
        DateInterval(start: start, duration: duration(now: now))
    }
}

extension TimeEntry {
    /// All entries, newest first. Open entries sort first because their start is latest.
    static var byStartDescending: [SortDescriptor<TimeEntry>] {
        [SortDescriptor(\.start, order: .reverse)]
    }

    /// Predicate matching the single open entry, if any.
    static var openPredicate: Predicate<TimeEntry> {
        #Predicate<TimeEntry> { $0.end == nil }
    }

    /// Entries overlapping `interval`, treating an open entry as running forever.
    ///
    /// An open entry's `nil` end is coalesced to `distantFuture` rather than
    /// force-unwrapped: SwiftData rejects `ForcedUnwrap` in a predicate at *runtime*
    /// with `unsupportedPredicate`, which silently empties every query using it.
    /// The sentinel and bounds are hoisted into locals because the `#Predicate`
    /// macro only accepts captured values, not `Date.distantFuture` inline.
    static func overlapping(_ interval: DateInterval) -> Predicate<TimeEntry> {
        let lower = interval.start
        let upper = interval.end
        let stillRunning = Date.distantFuture
        return #Predicate<TimeEntry> { entry in
            entry.start < upper && (entry.end ?? stillRunning) > lower
        }
    }

    /// `overlapping(_:)` narrowed to one project — what every week and day view uses.
    static func overlapping(_ interval: DateInterval, project: UUID) -> Predicate<TimeEntry> {
        let lower = interval.start
        let upper = interval.end
        let stillRunning = Date.distantFuture
        let target: UUID? = project
        return #Predicate<TimeEntry> { entry in
            entry.projectID == target
                && entry.start < upper
                && (entry.end ?? stillRunning) > lower
        }
    }

    /// Every entry belonging to one project, regardless of when.
    static func inProject(_ project: UUID) -> Predicate<TimeEntry> {
        let target: UUID? = project
        return #Predicate<TimeEntry> { $0.projectID == target }
    }

    /// Entries written before projects existed, awaiting adoption at launch.
    static var unassigned: Predicate<TimeEntry> {
        #Predicate<TimeEntry> { $0.projectID == nil }
    }
}
