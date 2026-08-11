import Foundation
import SwiftData
import Testing
@testable import TimeTracker

/// SwiftData validates predicates at *fetch* time, not compile time: an
/// unsupported expression (force-unwrap, for one) throws `unsupportedPredicate`
/// and quietly empties every `@Query` that uses it. These tests exercise each
/// shared predicate against a real store so that failure mode cannot return.
@MainActor
@Suite("Stored predicates")
struct TimeEntryPredicateTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: TimeEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    private let anchor = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Overlap finds closed and open entries inside the window")
    func overlapMatches() throws {
        let context = try makeContext()
        context.insert(TimeEntry(start: anchor, end: anchor + 3600))
        context.insert(TimeEntry(start: anchor + 7200))
        try context.save()

        let window = DateInterval(start: anchor - 3600, end: anchor + 86_400)
        let found = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.overlapping(window)))

        #expect(found.count == 2)
    }

    @Test("Overlap excludes entries wholly outside the window")
    func overlapExcludes() throws {
        let context = try makeContext()
        context.insert(TimeEntry(start: anchor - 86_400, end: anchor - 82_800)) // ends before
        context.insert(TimeEntry(start: anchor + 172_800, end: anchor + 176_400)) // starts after
        context.insert(TimeEntry(start: anchor, end: anchor + 3600)) // inside
        try context.save()

        let window = DateInterval(start: anchor - 3600, end: anchor + 86_400)
        let found = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.overlapping(window)))

        #expect(found.count == 1)
        #expect(found.first?.start == anchor)
    }

    @Test("An entry that starts before the window but is still open still matches")
    func openEntryStartedEarlier() throws {
        let context = try makeContext()
        context.insert(TimeEntry(start: anchor - 1_000_000))
        try context.save()

        let window = DateInterval(start: anchor - 3600, end: anchor + 86_400)
        let found = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.overlapping(window)))

        #expect(found.count == 1)
    }

    @Test("The open predicate matches only entries with no end")
    func openPredicate() throws {
        let context = try makeContext()
        context.insert(TimeEntry(start: anchor, end: anchor + 3600))
        context.insert(TimeEntry(start: anchor + 7200))
        try context.save()

        let found = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.openPredicate))

        #expect(found.count == 1)
        #expect(found.first?.isOpen == true)
    }

    @Test("A newly saved entry is visible to the overlap query that lists it")
    func savedEntryIsVisible() throws {
        let context = try makeContext()
        let day = DateInterval(start: anchor, end: anchor + 86_400)

        context.insert(TimeEntry(start: anchor + 3600, end: anchor + 7200))
        try context.save()

        let found = try context.fetch(FetchDescriptor<TimeEntry>(predicate: TimeEntry.overlapping(day)))
        #expect(found.count == 1)
    }
}
