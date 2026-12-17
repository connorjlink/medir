//
//  ContentView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI

@Observable
final class Project: Identifiable {
    let id: UUID
    var name: String
    var measurementSeriesCount: Int
    var lastModified: String

    init(
        id: UUID = UUID(),
        name: String,
        measurementSeriesCount: Int,
        lastModified: String
    ) {
        self.id = id
        self.name = name
        self.measurementSeriesCount = measurementSeriesCount
        self.lastModified = lastModified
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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var projects: [Project] = Project.sampleProjects
    @State private var searchText: String = ""
    @State private var projectPendingDeletion: Project?
    @State private var isDeleteDialogPresented: Bool = false

    private var trimmedSearch: String {
        return searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private var filteredProjects: [Project] {
        guard !trimmedSearch.isEmpty else {
            return projects
        }
        return projects.filter { $0.name.localizedCaseInsensitiveContains(trimmedSearch) }
    }

    private var projectsCountTitle: String {
        (filteredProjects.count == 1 ? "1 Project" : "\(filteredProjects.count) Projects") + (!trimmedSearch.isEmpty ? " - filtering \"\(trimmedSearch)\"" : "")
    }

    var body: some View {
        NavigationStack {
            projectsList
                .navigationTitle("Medir")
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            // TODO: Stub — open settings
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    bottomSearchAndCreateBar
                }
                .confirmationDialog(
                    "Delete Project?",
                    isPresented: $isDeleteDialogPresented,
                    presenting: projectPendingDeletion
                ) { project in
                    Button("Delete \"\(project.name)\"", role: .destructive) {
                        deleteProject(project)
                    }
                    Button("Cancel", role: .cancel) {
                        projectPendingDeletion = nil
                    }
                } message: { project in
                    Text("This will permanently remove \"\(project.name)\" and cannot be undone.")
                }
                .onChange(of: isDeleteDialogPresented) { _, isPresented in
                    if !isPresented {
                        projectPendingDeletion = nil
                    }
                }
        }
    }

    private var projectsList: some View {
        List {
            Section {
                if filteredProjects.isEmpty {
                    emptyStateView
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredProjects) { project in
                        ProjectCardRow(
                            project: project,
                            onTap: {
                                // TODO: Stub — edit project
                            }
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                projectPendingDeletion = project
                                isDeleteDialogPresented = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)

                            Button {
                                // TODO: Stub — export/share project
                            } label: {
                                Label("Export", systemImage: "square.and.arrow.up")
                            }
                            .tint(.accentColor)
                        }
                    }
                }
            } header: {
                Text(projectsCountTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.bottom, 4)
            }
        }
        .listStyle(.insetGrouped)
        .frame(maxWidth: horizontalSizeClass == .regular ? 840 : .infinity)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ContentUnavailableView(
                "No Projects",
                systemImage: "folder.badge.questionmark",
                description: Text("Tap + to create a new grading and sod project.")
            )
        } else {
            ContentUnavailableView.search(text: searchText)
        }
    }

    private var bottomSearchAndCreateBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.body.weight(.medium))

                    TextField("Search projects", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.body)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .glassEffect(.regular.interactive(), in: Capsule())

                Button {
                    // TODO: Stub — add new project
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Add Project")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: horizontalSizeClass == .regular ? 840 : .infinity)
        .frame(maxWidth: .infinity)
    }

    private func deleteProject(_ project: Project) {
        withAnimation {
            projects.removeAll { $0.id == project.id }
        }
        projectPendingDeletion = nil
    }
}

private struct ProjectCardRow: View {
    let project: Project
    let onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text("\(project.measurementSeriesCount) Measurement Series")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Last Modified: \(project.lastModified)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

#Preview("iPhone") {
    ContentView()
}

#Preview("iPad", traits: .landscapeLeft) {
    ContentView()
}
