//
//  ContentView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import Observation

@Observable
final class Project: Identifiable, Hashable {
    let id: UUID
    var name: String
    var measurementSeriesCount: Int
    var lastModified: String
    var series: [MeasurementSeries]

    init(
        id: UUID = UUID(),
        name: String,
        measurementSeriesCount: Int,
        lastModified: String,
        series: [MeasurementSeries] = MeasurementSeries.sampleSeries
    ) {
        self.id = id
        self.name = name
        self.measurementSeriesCount = measurementSeriesCount
        self.lastModified = lastModified
        self.series = series
    }
    
    static func == (lhs: Project, rhs: Project) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static var sampleProjects: [Project] {
        [
            Project(name: "Backyard Slope A", measurementSeriesCount: 4, lastModified: "Dec 17"),
            Project(name: "North Lawn Sod", measurementSeriesCount: 2, lastModified: "Dec 15"),
            Project(name: "Drainage Swale #1", measurementSeriesCount: 7, lastModified: "Dec 12"),
            Project(name: "Front Yard Grade", measurementSeriesCount: 3, lastModified: "Dec 08"),
            Project(name: "Side Patio Terrace", measurementSeriesCount: 5, lastModified: "Dec 02"),
            Project(name: "Back Yard", measurementSeriesCount: 4, lastModified: "Dec 01"),
            Project(name: "Being test", measurementSeriesCount: 4, lastModified: "Dec 00")
        ]
    }
}

struct ContentView: View {
    @State private var projects: [Project] = Project.sampleProjects
    @State private var selectedProject: Project?
    @State private var isSettingsPresented = false

    var body: some View {
        NavigationStack {
            ManagedEntityListView(
                items: $projects,
                navigationTitle: "Medir",
                entitySingularName: "Project",
                entityPluralName: "Projects",
                searchPrompt: "Search projects",
                addButtonLabel: "Add Project",
                emptyDescription: "Tap + to create a new project.",
                searchableText: \.name,
                onCreate: { completeCreate in
                    let newProject = Project(
                        name: "",
                        measurementSeriesCount: 0,
                        lastModified: formattedToday(),
                        series: []
                    )
                    completeCreate(newProject)
                },
                finalizeItem: { project, allProjects in
                    finalizeTitle(
                        for: project,
                        currentName: project.name,
                        existingNames: Set(allProjects.map(\.name)),
                        defaultPrefix: "New Project"
                    ) { project.name = $0 }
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
    }
}

struct MeasurementSeriesView: View {
    @Bindable var project: Project

    @State private var selectedSeries: MeasurementSeries?
    @State private var isKindDialogPresented: Bool = false
    @State private var pendingCreationCompletion: ((MeasurementSeries) -> Void)?

    var body: some View {
        ManagedEntityListView(
            items: $project.series,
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
                project.measurementSeriesCount = project.series.count
            },
            onExport: { _ in
                // TODO: Stub — export/share measurement series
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
            measurements: [],
            lastModified: formattedToday()
        )
        completeCreate(newSeries)
    }
}


private struct ProjectCardRow: View {
    @Bindable var project: Project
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

                Text("\(project.measurementSeriesCount) Measurement Series")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("Last Modified: \(project.lastModified)")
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

                Text("\(series.kind.title) • \(series.measurements.count) Measurements")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("Last Modified: \(series.lastModified)")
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

private func formattedToday() -> String {
    Date.now.formatted(.dateTime.month(.abbreviated).day(.twoDigits))
}

#Preview("Projects") {
    ContentView()
}

#Preview("Measurement Series") {
    NavigationStack {
        MeasurementSeriesView(project: Project.sampleProjects[0])
    }
}
