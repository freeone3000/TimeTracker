import SwiftUI
import SwiftData

@main
struct TimeTrackerApp: App {
    /// The single on-disk store. Failing to open it is unrecoverable, so we
    /// trap rather than silently losing the user's timesheet.
    private let container: ModelContainer = {
        do {
            return try ModelContainer(for: TimeEntry.self, Project.self)
        } catch {
            fatalError("Could not open the time tracking store: \(error)")
        }
    }()

    init() {
        // There must always be a project to clock into, and entries logged before
        // projects existed need adopting. Both are cheap no-ops once satisfied.
        try? ProjectStore(context: ModelContext(container)).bootstrap()
    }

    var body: some Scene {
        WindowGroup {
            ClockView()
        }
        .modelContainer(container)
    }
}
