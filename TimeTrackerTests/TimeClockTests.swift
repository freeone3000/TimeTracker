import Foundation
import SwiftData
import Testing
@testable import TimeTracker

@MainActor
@Suite("Clock state machine")
struct TimeClockTests {
    private func makeClock() throws -> (TimeClock, ModelContext) {
        let container = try ModelContainer(
            for: TimeEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        return (TimeClock(context: context), context)
    }

    private func allEntries(_ context: ModelContext) throws -> [TimeEntry] {
        try context.fetch(FetchDescriptor<TimeEntry>(sortBy: [SortDescriptor(\.start)]))
    }

    @Test("Clocking in opens exactly one entry")
    func clockIn() throws {
        let (clock, context) = try makeClock()
        let start = Date(timeIntervalSince1970: 1_000_000)

        try clock.clockIn(at: start)

        let entries = try allEntries(context)
        #expect(entries.count == 1)
        #expect(entries[0].start == start)
        #expect(entries[0].isOpen)
    }

    @Test("Clocking in twice does not create a second entry")
    func doubleClockIn() throws {
        let (clock, context) = try makeClock()
        let start = Date(timeIntervalSince1970: 1_000_000)

        try clock.clockIn(at: start)
        try clock.clockIn(at: start + 60)

        let entries = try allEntries(context)
        #expect(entries.count == 1)
        #expect(entries[0].start == start)
    }

    @Test("Clocking out closes the open entry")
    func clockOut() throws {
        let (clock, context) = try makeClock()
        let start = Date(timeIntervalSince1970: 1_000_000)

        try clock.clockIn(at: start)
        try clock.clockOut(at: start + 3600)

        let entries = try allEntries(context)
        #expect(entries.count == 1)
        #expect(entries[0].end == start + 3600)
        #expect(entries[0].duration() == 3600)
    }

    @Test("Clocking out while clocked out does nothing")
    func clockOutWhenIdle() throws {
        let (clock, context) = try makeClock()
        #expect(try clock.clockOut() == nil)
        #expect(try allEntries(context).isEmpty)
    }

    @Test("Clocking out before the start clamps to a zero-length span")
    func backwardsClockOut() throws {
        let (clock, _) = try makeClock()
        let start = Date(timeIntervalSince1970: 1_000_000)

        try clock.clockIn(at: start)
        let entry = try #require(try clock.clockOut(at: start - 500))

        #expect(entry.duration() == 0)
    }

    @Test("Toggle alternates and reports the resulting state")
    func toggle() throws {
        let (clock, _) = try makeClock()
        #expect(try clock.toggle() == true)
        #expect(try clock.toggle() == false)
        #expect(try clock.toggle() == true)
    }

    @Test("Stray open entries are closed so only the newest stays open")
    func repairsDuplicateOpenEntries() throws {
        let (clock, context) = try makeClock()
        let start = Date(timeIntervalSince1970: 1_000_000)
        context.insert(TimeEntry(start: start))
        context.insert(TimeEntry(start: start + 3600))
        try context.save()

        let open = try #require(try clock.openEntry())

        #expect(open.start == start + 3600)
        #expect(try allEntries(context).filter(\.isOpen).count == 1)
    }
}
