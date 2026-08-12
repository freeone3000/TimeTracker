import Foundation
import SwiftData
import Testing
@testable import TimeTracker

@MainActor
@Suite("Project store")
struct ProjectStoreTests {
    private func makeStore() throws -> (ProjectStore, ModelContext) {
        let container = try ModelContainer(
            for: TimeEntry.self, Project.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        return (ProjectStore(context: context), context)
    }

    private let anchor = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Bootstrap creates the default project in an empty store")
    func bootstrapCreatesDefault() throws {
        let (store, _) = try makeStore()

        let project = try store.bootstrap()

        #expect(project.name == Project.defaultName)
        #expect(try store.projects().count == 1)
    }

    @Test("Bootstrap is idempotent")
    func bootstrapRunsTwice() throws {
        let (store, _) = try makeStore()

        let first = try store.bootstrap()
        let second = try store.bootstrap()

        #expect(first.id == second.id)
        #expect(try store.projects().count == 1)
    }

    @Test("Bootstrap adopts entries written before projects existed")
    func bootstrapAdoptsOrphans() throws {
        let (store, context) = try makeStore()
        context.insert(TimeEntry(start: anchor, end: anchor + 3600))
        context.insert(TimeEntry(start: anchor + 7200))
        try context.save()

        let project = try store.bootstrap()

        let adopted = try context.fetch(
            FetchDescriptor<TimeEntry>(predicate: TimeEntry.inProject(project.id))
        )
        #expect(adopted.count == 2)
        let orphans = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.unassigned))
        #expect(orphans.isEmpty)
    }

    @Test("Bootstrap adopts orphans into the existing project, not a new one")
    func bootstrapAdoptsIntoExistingProject() throws {
        let (store, context) = try makeStore()
        let existing = try store.create(named: "Acme")
        context.insert(TimeEntry(start: anchor, end: anchor + 3600))
        try context.save()

        let project = try store.bootstrap()

        #expect(project.id == existing.id)
        #expect(try store.projects().count == 1)
        #expect(try store.entryCount(for: existing) == 1)
    }

    @Test("Names are trimmed, and blank ones rejected")
    func naming() throws {
        let (store, _) = try makeStore()

        let project = try store.create(named: "  Acme Corp \n")
        #expect(project.name == "Acme Corp")

        #expect(throws: ProjectError.self) { try store.create(named: "   ") }
        #expect(try store.projects().count == 1)
    }

    @Test("Renaming keeps the id, so its entries stay attached")
    func rename() throws {
        let (store, context) = try makeStore()
        let project = try store.create(named: "Acme")
        context.insert(TimeEntry(start: anchor, end: anchor + 3600, projectID: project.id))
        try context.save()

        try store.rename(project, to: "Acme Corp")

        #expect(project.name == "Acme Corp")
        #expect(try store.entryCount(for: project) == 1)
    }

    @Test("Deleting a project takes its entries and leaves other projects alone")
    func deleteCascades() throws {
        let (store, context) = try makeStore()
        let doomed = try store.create(named: "Doomed")
        let keeper = try store.create(named: "Keeper")
        context.insert(TimeEntry(start: anchor, end: anchor + 3600, projectID: doomed.id))
        context.insert(TimeEntry(start: anchor, end: anchor + 3600, projectID: keeper.id))
        try context.save()

        try store.delete(doomed)

        #expect(try store.projects().map(\.name) == ["Keeper"])
        let remaining = try context.fetch(FetchDescriptor<TimeEntry>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.projectID == keeper.id)
    }

    @Test("The last project cannot be deleted")
    func cannotDeleteLastProject() throws {
        let (store, _) = try makeStore()
        let only = try store.bootstrap()

        #expect(throws: ProjectError.self) { try store.delete(only) }
        #expect(try store.projects().count == 1)
    }

    @Test("Projects list in creation order")
    func ordering() throws {
        let (store, _) = try makeStore()
        try store.create(named: "First")
        try store.create(named: "Second")
        try store.create(named: "Third")

        #expect(try store.projects().map(\.name) == ["First", "Second", "Third"])
    }
}
