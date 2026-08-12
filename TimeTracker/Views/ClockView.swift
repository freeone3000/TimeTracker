import SwiftUI
import SwiftData

/// Root screen: the clock in/out button plus the summary for the browsed week.
struct ClockView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar

    /// Drives the button's state. Querying (rather than caching a flag) keeps the
    /// UI honest if the store changes from anywhere else. Deliberately *not*
    /// scoped to the selected project: the status line has to be able to say that
    /// another project's clock is running.
    @Query(filter: TimeEntry.openPredicate, sort: TimeEntry.byStartDescending)
    private var openEntries: [TimeEntry]

    @Query(sort: Project.byCreation) private var projects: [Project]

    /// Survives launches. Holds a `Project.id` as a string because `@AppStorage`
    /// cannot store a `UUID`.
    @AppStorage("SelectedProjectID") private var selectedProjectID = ""

    /// 0 = this week, -1 = last week, and so on. Never positive.
    @State private var weekOffset = 0
    @State private var errorMessage: String?
    @State private var isManagingProjects = false
    @State private var isCreatingProject = false
    @State private var newProjectName = ""

    /// Falls back to the first project so a stale or empty stored id still lands
    /// somewhere sensible.
    private var selectedProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    private var openEntry: TimeEntry? { openEntries.first }

    /// The clock is only "in" when the running span belongs to the shown project.
    private func isClockedIn(on project: Project) -> Bool {
        openEntry?.projectID == project.id
    }

    /// Name of the project whose clock is running, when it is not this one.
    private func otherRunningProject(than project: Project) -> Project? {
        guard let openEntry, openEntry.projectID != project.id else { return nil }
        return projects.first { $0.id == openEntry.projectID }
    }

    private var week: DateInterval {
        let anchor = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now) ?? .now
        return TimeSummary.week(containing: anchor, calendar: calendar)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let project = selectedProject {
                    // The summary is fixed-height and the button is flexible, so the
                    // button soaks up whatever vertical space is left: no scrolling on
                    // a normal phone. The ScrollView is the safety valve for short
                    // screens and large Dynamic Type, where the content cannot fit.
                    GeometryReader { proxy in
                        ScrollView {
                            VStack(spacing: 12) {
                                clockButton(for: project)
                                statusLine(for: project)
                                WeekSummaryView(
                                    week: week,
                                    project: project,
                                    isCurrentWeek: weekOffset == 0
                                )
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .frame(minHeight: proxy.size.height)
                        }
                    }
                } else {
                    // Only visible for the instant before `bootstrap()` lands.
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(selectedProject?.name ?? "Time Tracker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let project = selectedProject {
                    ToolbarItem(placement: .principal) {
                        ProjectMenu(
                            projects: projects,
                            current: project,
                            selectedProjectID: $selectedProjectID,
                            onNewProject: {
                                newProjectName = ""
                                isCreatingProject = true
                            },
                            onManageProjects: { isManagingProjects = true }
                        )
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        step(-1)
                    } label: {
                        Label("Previous week", systemImage: "chevron.left")
                    }
                    .accessibilityHint("Show the previous week's summary")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        step(1)
                    } label: {
                        Label("Next week", systemImage: "chevron.right")
                    }
                    .disabled(weekOffset >= 0)
                    .accessibilityHint("Show the next week's summary")
                }
            }
            .alert("Something went wrong", isPresented: showingError) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(isPresented: $isManagingProjects) {
                ManageProjectsView()
            }
            .projectNameAlert(
                "New Project",
                confirm: "Create",
                isPresented: $isCreatingProject,
                name: $newProjectName
            ) { name in
                createProject(named: name)
            }
        }
        // Covers previews and any store the app-level bootstrap did not reach.
        .task { ensureProjectExists() }
        // The selected project can be deleted from the manage sheet.
        .onChange(of: projects.map(\.id)) { _, _ in ensureProjectExists() }
    }

    // MARK: - Pieces

    private func clockButton(for project: Project) -> some View {
        let isClockedIn = isClockedIn(on: project)
        return Button {
            toggleClock(for: project)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: isClockedIn ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 44, weight: .semibold))
                Text(isClockedIn ? "CLOCK OUT" : "CLOCK IN")
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            // The button is the only flexible element in the stack, so it gives up
            // whatever the full-size summary needs rather than the rows shrinking.
            // The cap keeps it from ballooning on an iPad.
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: 240)
            .foregroundStyle(.white)
            .background(isClockedIn ? Color.red : Color.green, in: .rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .contentShape(.rect(cornerRadius: 24))
        .sensoryFeedback(.impact, trigger: isClockedIn)
        .animation(.snappy, value: isClockedIn)
        .accessibilityLabel(isClockedIn ? "Clock out" : "Clock in")
    }

    /// Fixed height so clocking in or out does not resize the button underneath it.
    private func statusLine(for project: Project) -> some View {
        Group {
            if let openEntry, openEntry.projectID == project.id {
                // Ticks once a second so the running total stays live.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 2) {
                        Text(openEntry.duration(now: context.date).hoursMinutesSecondsText)
                            .font(.system(.title, design: .monospaced, weight: .semibold))
                            .contentTransition(.numericText())
                        Text("Since \(openEntry.start.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            } else if let other = otherRunningProject(than: project) {
                // Says where the running clock actually is, so clocking in here
                // does not look like it came out of nowhere when it stops that one.
                VStack(spacing: 2) {
                    Text("Clocked in on \(other.name)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                    Text("Clocking in here stops that clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Not clocked in")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 52)
    }

    // MARK: - Actions

    private var showingError: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func step(_ delta: Int) {
        withAnimation(.snappy) {
            weekOffset = min(0, weekOffset + delta)
        }
    }

    private func toggleClock(for project: Project) {
        do {
            try TimeClock(context: context).toggle(project: project.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createProject(named name: String) {
        do {
            // Switching to what you just created is the only useful outcome.
            let project = try ProjectStore(context: context).create(named: name)
            selectedProjectID = project.id.uuidString
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Keeps the stored selection pointing at a project that still exists — the
    /// selected one can be deleted from the manage sheet.
    private func ensureProjectExists() {
        do {
            let fallback = try ProjectStore(context: context).bootstrap()
            if projects.contains(where: { $0.id.uuidString == selectedProjectID }) { return }
            selectedProjectID = (projects.first ?? fallback).id.uuidString
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ClockView()
        .modelContainer(for: [TimeEntry.self, Project.self], inMemory: true)
}
