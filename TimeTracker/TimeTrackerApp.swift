import SwiftUI
import SwiftData

@main
struct TimeTrackerApp: App {
    /// The single on-disk store. Failing to open it is unrecoverable, so we
    /// trap rather than silently losing the user's timesheet.
    private let container: ModelContainer = {
        do {
            return try ModelContainer(for: TimeEntry.self)
        } catch {
            fatalError("Could not open the time tracking store: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ClockView()
        }
        .modelContainer(container)
    }
}
