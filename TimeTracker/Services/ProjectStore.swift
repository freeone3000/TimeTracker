import Foundation
import SwiftData

/// Create / rename / delete for projects, plus the launch-time invariant that
/// there is always at least one project and no entry is left unassigned.
///
/// Kept out of the views for the same reason as `TimeClock`: the rules are
/// testable without any UI.
@MainActor
struct ProjectStore {
    let context: ModelContext

    /// Projects in display order.
    func projects() throws -> [Project] {
        try context.fetch(FetchDescriptor<Project>(sortBy: Project.byCreation))
    }

    /// Guarantees a usable starting state, and is safe to run on every launch.
    ///
    /// Creates the default project when the store has none, and adopts entries
    /// written before projects existed so they do not vanish from every view.
    @discardableResult
    func bootstrap() throws -> Project {
        let existing = try projects()
        let fallback = try existing.first ?? create(named: Project.defaultName)

        let orphans = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.unassigned))
        guard !orphans.isEmpty else { return fallback }
        for orphan in orphans { orphan.projectID = fallback.id }
        try context.save()
        return fallback
    }

    /// Adds a project. The name is trimmed; whitespace-only names are rejected.
    @discardableResult
    func create(named name: String) throws -> Project {
        guard let clean = Project.sanitized(name) else { throw ProjectError.emptyName }
        let project = Project(name: clean)
        context.insert(project)
        try context.save()
        return project
    }

    func rename(_ project: Project, to name: String) throws {
        guard let clean = Project.sanitized(name) else { throw ProjectError.emptyName }
        project.name = clean
        try context.save()
    }

    /// Deletes a project *and every entry logged against it*.
    ///
    /// Entries are removed explicitly because `projectID` is a scalar, not a
    /// relationship, so SwiftData has no cascade rule to apply. Refuses to remove
    /// the last project — the app has nowhere to put the clock without one.
    func delete(_ project: Project) throws {
        guard try projects().count > 1 else { throw ProjectError.lastProject }
        let entries = try context.fetch(
            FetchDescriptor<TimeEntry>(predicate: TimeEntry.inProject(project.id))
        )
        for entry in entries { context.delete(entry) }
        context.delete(project)
        try context.save()
    }

    /// How many spans `delete(_:)` would take with it, for the confirmation prompt.
    func entryCount(for project: Project) throws -> Int {
        try context.fetchCount(
            FetchDescriptor<TimeEntry>(predicate: TimeEntry.inProject(project.id))
        )
    }
}

enum ProjectError: LocalizedError {
    case emptyName
    case lastProject

    var errorDescription: String? {
        switch self {
        case .emptyName: "Give the project a name."
        case .lastProject: "You need at least one project. Add another before deleting this one."
        }
    }
}
