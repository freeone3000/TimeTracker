import Foundation
import SwiftData

/// A named bucket of tracked time.
///
/// Entries reference their project by `id` rather than through a SwiftData
/// relationship — see `TimeEntry.projectID` for why.
@Model
final class Project {
    /// Stable identity; this is what `TimeEntry.projectID` stores.
    var id: UUID
    var name: String
    /// Creation order is the display order, so the list never reshuffles itself.
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

extension Project {
    /// Oldest first: the default project stays at the top and new ones append.
    static var byCreation: [SortDescriptor<Project>] {
        [SortDescriptor(\.createdAt, order: .forward)]
    }

    /// Name given to the project that adopts pre-existing entries on first launch.
    static let defaultName = "General"

    /// Trimmed, length-capped name, or `nil` when the user typed only whitespace.
    static func sanitized(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(60))
    }
}
