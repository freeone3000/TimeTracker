import SwiftUI
import SwiftData

/// The project switcher, shown as the navigation bar's title.
///
/// It lives in the title slot deliberately: the week chevrons already own both
/// bar edges, and the main screen's vertical budget is spoken for by the clock
/// button, so a selector anywhere in the content would come straight out of it.
struct ProjectMenu: View {
    let projects: [Project]
    let current: Project
    @Binding var selectedProjectID: String
    let onNewProject: () -> Void
    let onManageProjects: () -> Void

    var body: some View {
        Menu {
            Picker("Project", selection: $selectedProjectID) {
                ForEach(projects) { project in
                    Text(project.name).tag(project.id.uuidString)
                }
            }
            Divider()
            Button("New Project…", systemImage: "plus") { onNewProject() }
            Button("Manage Projects…", systemImage: "folder") { onManageProjects() }
        } label: {
            HStack(spacing: 4) {
                Text(current.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(.primary)
            // Leaves room for the week chevrons rather than pushing against them.
            .frame(maxWidth: 200)
        }
        .accessibilityLabel("Project: \(current.name)")
        .accessibilityHint("Switch project")
    }
}

/// Add, rename and delete projects.
struct ManageProjectsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: Project.byCreation) private var projects: [Project]

    @State private var isAdding = false
    @State private var renaming: Project?
    @State private var nameDraft = ""
    @State private var pendingDeletion: Project?
    @State private var pendingDeletionCount = 0
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(projects) { project in
                        Button {
                            nameDraft = project.name
                            renaming = project
                        } label: {
                            HStack {
                                Text(project.name)
                                Spacer()
                                Image(systemName: "pencil")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Delete", role: .destructive) { confirmDeletion(of: project) }
                        }
                    }
                } footer: {
                    Text("Deleting a project also deletes every span logged against it.")
                }
            }
            .navigationTitle("Projects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        nameDraft = ""
                        isAdding = true
                    } label: {
                        Label("New project", systemImage: "plus")
                    }
                }
            }
            .projectNameAlert("New Project", confirm: "Create", isPresented: $isAdding, name: $nameDraft) { name in
                perform { try store.create(named: name) }
            }
            .projectNameAlert("Rename Project", confirm: "Rename", isPresented: isRenaming, name: $nameDraft) { name in
                guard let project = renaming else { return }
                perform { try store.rename(project, to: name) }
            }
            .confirmationDialog(
                pendingDeletion.map { "Delete “\($0.name)”?" } ?? "",
                isPresented: isConfirmingDeletion,
                titleVisibility: .visible
            ) {
                Button("Delete Project", role: .destructive) {
                    guard let project = pendingDeletion else { return }
                    perform { try store.delete(project) }
                }
            } message: {
                Text(
                    pendingDeletionCount == 1
                    ? "1 logged span will be deleted too. This cannot be undone."
                    : "\(pendingDeletionCount) logged spans will be deleted too. This cannot be undone."
                )
            }
            .alert("Something went wrong", isPresented: showingError) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var store: ProjectStore { ProjectStore(context: context) }

    private var isRenaming: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var isConfirmingDeletion: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private var showingError: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func confirmDeletion(of project: Project) {
        pendingDeletionCount = (try? store.entryCount(for: project)) ?? 0
        pendingDeletion = project
    }

    /// Runs a store mutation, surfacing failures instead of swallowing them.
    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Shared name prompt

extension View {
    /// Single-field alert used for both creating and renaming a project.
    func projectNameAlert(
        _ title: String,
        confirm: String,
        isPresented: Binding<Bool>,
        name: Binding<String>,
        action: @escaping (String) -> Void
    ) -> some View {
        alert(title, isPresented: isPresented) {
            TextField("Name", text: name)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {}
            Button(confirm) { action(name.wrappedValue) }
        }
    }
}

#Preview {
    ManageProjectsView()
        .modelContainer(for: [TimeEntry.self, Project.self], inMemory: true)
}
