//
//  ContentView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @Query(sort: \Project.lastModified, order: .reverse) private var projects: [Project]
    @State private var selectedProject: Project?
    @State private var isSettingsPresented = false

    var body: some View {
        NavigationStack {
            ManagedEntityListView(
                items: projects,
                navigationTitle: "Medir",
                entitySingularName: "Project",
                entityPluralName: "Projects",
                searchPrompt: "Search projects",
                addButtonLabel: "Add Project",
                emptyDescription: "Tap + to create a new project.",
                searchableText: \.name,
                onCreate: { completeCreate in
                    completeCreate(Project(name: ""))
                },
                finalizeItem: { project, allProjects in
                    finalizeTitle(
                        for: project,
                        currentName: project.name,
                        existingNames: Set(allProjects.map(\.name)),
                        defaultPrefix: "New Project"
                    ) { project.name = $0 }
                    project.markModified()
                },
                onExport: { _ in
                    // TODO: Stub - export/share project
                },
                onSelect: { project in
                    selectedProject = project
                },
                rowContent: { project, focusedID, onCommit in
                    ProjectCardRow(
                        project: project,
                        focusedProjectID: focusedID,
                        onCommitName: onCommit
                    )
                },
                trailingToolbar: {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            )
            .navigationDestination(isPresented: $isSettingsPresented) {
                MeasurementSettingsView()
            }
            .navigationDestination(item: $selectedProject) { project in
                MeasurementSeriesView(project: project)
            }
        }
        .alert(
            "Couldn't Save Changes",
            isPresented: Binding(
                get: { persistenceStatus.saveError != nil },
                set: { isPresented in
                    if !isPresented {
                        persistenceStatus.dismissSaveError()
                    }
                }
            )
        ) {
            Button("Retry") {
                persistenceStatus.retrySave(modelContext)
            }
            Button("Dismiss", role: .cancel) {
                persistenceStatus.dismissSaveError()
            }
        } message: {
            Text(persistenceStatus.saveError ?? "Your changes are still pending.")
        }
    }
}

struct MeasurementSeriesView: View {
    @Bindable var project: Project

    @State private var selectedSeries: MeasurementSeries?
    @State private var isKindDialogPresented: Bool = false
    @State private var pendingCreationCompletion: ((MeasurementSeries) -> Void)?

    private var sortedSeries: [MeasurementSeries] {
        (project.series ?? []).sorted { $0.lastModified > $1.lastModified }
    }

    var body: some View {
        ManagedEntityListView(
            items: sortedSeries,
            navigationTitle: project.name,
            entitySingularName: "Measurement Series",
            entityPluralName: "Measurement Series",
            searchPrompt: "Search measurement series",
            addButtonLabel: "Add Measurement Series",
            emptyDescription: "Tap + to create a new measurement series.",
            searchableText: \.name,
            onCreate: { completeCreate in
                pendingCreationCompletion = completeCreate
                isKindDialogPresented = true
            },
            finalizeItem: { series, allSeries in
                finalizeTitle(
                    for: series,
                    currentName: series.name,
                    existingNames: Set(allSeries.map(\.name)),
                    defaultPrefix: "New Series"
                ) { series.name = $0 }
                series.markModified()
            },
            onExport: { _ in
                // TODO: Stub — export/share measurement series
            },
            onDelete: { _ in
                project.markModified()
            },
            onSelect: { series in
                selectedSeries = series
            },
            rowContent: { series, focusedID, onCommit in
                MeasurementSeriesRow(
                    series: series,
                    focusedSeriesID: focusedID,
                    onCommitName: onCommit
                )
            }
        )
        .navigationDestination(item: $selectedSeries) { series in
            SeriesDetailRouterView(projectName: project.name, series: series)
        }
        .confirmationDialog(
            "New Measurement Series",
            isPresented: $isKindDialogPresented
        ) {
            Button("Distance") {
                createSeries(kind: .distance)
            }
            Button("Area") {
                createSeries(kind: .area)
            }
            Button("Cancel", role: .cancel) {
                pendingCreationCompletion = nil
            }
        } message: {
            Text("Choose whether this series records distance or area measurements.")
        }
        .onChange(of: isKindDialogPresented) { _, isPresented in
            if !isPresented {
                pendingCreationCompletion = nil
            }
        }
    }

    private func createSeries(kind: MeasurementKind) {
        guard let completeCreate = pendingCreationCompletion else { return }
        pendingCreationCompletion = nil

        let newSeries = MeasurementSeries(
            name: "",
            kind: kind,
            project: project
        )
        project.markModified()
        completeCreate(newSeries)
    }
}


private struct ProjectCardRow: View {
    @Bindable var project: Project
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    var focusedProjectID: FocusState<UUID?>.Binding
    let onCommitName: () -> Void
    // remember 260
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Project Name", text: $project.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .submitLabel(.done)
                    .focused(focusedProjectID, equals: project.id)
                    .onSubmit(onCommitName)
                    .onChange(of: project.name) { _, _ in
                        persistenceStatus.save(modelContext)
                    }

                Text("\(project.measurementSeriesCount) Measurement Series")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("Last Modified: \(project.formattedLastModified)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

private struct MeasurementSeriesRow: View {
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    var focusedSeriesID: FocusState<UUID?>.Binding
    let onCommitName: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Series Name", text: $series.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .submitLabel(.done)
                    .focused(focusedSeriesID, equals: series.id)
                    .onSubmit(onCommitName)
                    .onChange(of: series.name) { _, _ in
                        persistenceStatus.save(modelContext)
                    }

                Text("\(series.kind.title) • \(series.measurements.count) Measurements")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("Last Modified: \(series.formattedLastModified)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

private func finalizeTitle<T: Identifiable>(
    for item: T,
    currentName: String,
    existingNames: Set<String>,
    defaultPrefix: String,
    assign: (String) -> Void
) {
    let trimmed = currentName.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
        var counter = 1
        while existingNames.contains("\(defaultPrefix) \(counter)") {
            counter += 1
        }
        assign("\(defaultPrefix) \(counter)")
    } else {
        assign(trimmed)
    }
}

#Preview("Projects") {
    ContentView()
        .environment(PersistenceStatus())
        .modelContainer(for: [Project.self, MeasurementSeries.self, MeasurementEntry.self], inMemory: true)
}

#Preview("Measurement Series") {
    NavigationStack {
        MeasurementSeriesView(project: Project(name: "Backyard"))
    }
    .environment(PersistenceStatus())
    .modelContainer(for: [Project.self, MeasurementSeries.self, MeasurementEntry.self], inMemory: true)
}
