//
//  ContentView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @Query(sort: \Project.lastModified, order: .reverse) private var projects: [Project]
    @State private var selectedProject: Project?
    @State private var isSettingsPresented = false
    @State private var isArchiveImporterPresented = false
    @State private var importNotice: ImportNotice?
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    @AppStorage("squareUnitsPerRoll") private var squareUnitsPerRoll = 100.0

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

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
                shareItem: { MedirArchiveFile(project: $0) },
                shareSummary: { projectSummary(for: $0) },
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
                    HStack {
                        Button {
                            isArchiveImporterPresented = true
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                        }
                        .accessibilityLabel("Import Share File")

                        Button {
                            isSettingsPresented = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
            )
            .navigationDestination(isPresented: $isSettingsPresented) {
                MeasurementSettingsView()
            }
            .navigationDestination(item: $selectedProject) { project in
                MeasurementSeriesView(project: project)
            }
            .fileImporter(
                isPresented: $isArchiveImporterPresented,
                allowedContentTypes: [.medirArchive],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else {
                        importNotice = ImportNotice(
                            title: "Couldn't Import Share File",
                            message: "No file was selected."
                        )
                        return
                    }
                    importArchive(from: url)
                case .failure(let error):
                    importNotice = ImportNotice(
                        title: "Couldn't Import Share File",
                        message: error.localizedDescription
                    )
                }
            }
            .onOpenURL(perform: importArchive)
            .alert(item: $importNotice) { notice in
                Alert(
                    title: Text(notice.title),
                    message: Text(notice.message),
                    dismissButton: .default(Text("OK"))
                )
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

    private func importArchive(from url: URL) {
        let hasScopedAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasScopedAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let project = try MedirArchiveCodec.importProject(from: Data(contentsOf: url))
            let existingProjects = try modelContext.fetch(FetchDescriptor<Project>())
            ensureUniqueIdentifiers(in: project, against: existingProjects)
            let importedName = project.name
            modelContext.insert(project)
            persistenceStatus.save(modelContext)

            if persistenceStatus.saveError == nil {
                importNotice = ImportNotice(
                    title: "Share File Imported",
                    message: "\"\(importedName)\" is ready in your projects."
                )
            }
        } catch {
            importNotice = ImportNotice(
                title: "Couldn't Import Share File",
                message: error.localizedDescription
            )
        }
    }

    private func projectSummary(for project: Project) -> String {
        let seriesSummaries = (project.series ?? [])
            .sorted { $0.lastModified > $1.lastModified }
            .map { series in
                switch series.kind {
                case .distance:
                    let total = series.totalValue.formatted(.number.precision(.fractionLength(0...2)))
                    return """
                    \(series.name) — Distance
                    Total distance: \(total) \(selectedUnit.label)
                    """
                case .area:
                    let total = series.totalValue.formatted(.number.precision(.fractionLength(0...2)))
                    let estimate = AreaMaterialEstimate(
                        totalArea: series.totalValue,
                        areaPerRoll: squareUnitsPerRoll
                    )
                    let rollLabel = estimate.rolls == 1 ? "roll" : "rolls"
                    let squareLabel = estimate.squares == 1 ? "square" : "squares"
                    return """
                    \(series.name) — Area
                    Total area: \(total) \(selectedUnit.areaLabel)
                    Estimated materials: \(estimate.rolls) \(rollLabel), \(estimate.squares) \(squareLabel)
                    """
                }
            }

        let sections = seriesSummaries.isEmpty
            ? "No measurement series recorded."
            : seriesSummaries.joined(separator: "\n\n")
        return """
        PROJECT SUMMARY
        \(project.name)

        \(sections)
        """
    }

    private func ensureUniqueIdentifiers(in importedProject: Project, against existingProjects: [Project]) {
        var identifiers = Set(existingProjects.flatMap { project in
            [project.id] + (project.series ?? []).flatMap { series in
                [series.id] + series.measurements.map(\.id)
            }
        })

        func uniqueIdentifier(for id: UUID) -> UUID {
            if identifiers.insert(id).inserted {
                return id
            }
            var replacement = UUID()
            while !identifiers.insert(replacement).inserted {
                replacement = UUID()
            }
            return replacement
        }

        importedProject.id = uniqueIdentifier(for: importedProject.id)
        for series in importedProject.series ?? [] {
            series.id = uniqueIdentifier(for: series.id)
            for measurement in series.measurements {
                measurement.id = uniqueIdentifier(for: measurement.id)
            }
        }
    }
}

private struct ImportNotice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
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
