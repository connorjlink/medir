//
//  ManagedEntityListView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import SwiftData

struct ManagedEntityListView<Item: PersistentModel, RowContent: View, TrailingToolbar: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus

    let items: [Item]
    let navigationTitle: String
    let entitySingularName: String
    let entityPluralName: String
    let searchPrompt: String
    let addButtonLabel: String
    let emptyDescription: String

    let searchableText: (Item) -> String
    let onCreate: (@escaping (Item) -> Void) -> Void
    let finalizeItem: (Item, [Item]) -> Void
    let shareItem: ((Item) -> MedirArchiveFile)?
    let shareSummary: ((Item) -> String)?
    let onDelete: (Item) -> Void
    let onSelect: (Item) -> Void
    let rowContent: (Item, FocusState<Item.ID?>.Binding, @escaping () -> Void) -> RowContent
    let trailingToolbar: () -> TrailingToolbar

    @State private var searchText: String = ""
    @State private var itemPendingDeletion: Item?
    @State private var messagePendingShare: ShareableMessage?
    @State private var isDeleteDialogPresented: Bool = false
    @State private var lastEditDismissDate: Date = .distantPast
    @FocusState private var focusedItemID: Item.ID?
    @FocusState private var isSearchFocused: Bool

    init(
        items: [Item],
        navigationTitle: String,
        entitySingularName: String,
        entityPluralName: String,
        searchPrompt: String,
        addButtonLabel: String,
        emptyDescription: String,
        searchableText: @escaping (Item) -> String,
        onCreate: @escaping (@escaping (Item) -> Void) -> Void,
        finalizeItem: @escaping (Item, [Item]) -> Void,
        shareItem: ((Item) -> MedirArchiveFile)? = nil,
        shareSummary: ((Item) -> String)? = nil,
        onDelete: @escaping (Item) -> Void = { _ in },
        onSelect: @escaping (Item) -> Void = { _ in },
        @ViewBuilder rowContent: @escaping (Item, FocusState<Item.ID?>.Binding, @escaping () -> Void) -> RowContent,
        @ViewBuilder trailingToolbar: @escaping () -> TrailingToolbar = { EmptyView() }
    ) {
        self.items = items
        self.navigationTitle = navigationTitle
        self.entitySingularName = entitySingularName
        self.entityPluralName = entityPluralName
        self.searchPrompt = searchPrompt
        self.addButtonLabel = addButtonLabel
        self.emptyDescription = emptyDescription
        self.searchableText = searchableText
        self.onCreate = onCreate
        self.finalizeItem = finalizeItem
        self.shareItem = shareItem
        self.shareSummary = shareSummary
        self.onDelete = onDelete
        self.onSelect = onSelect
        self.rowContent = rowContent
        self.trailingToolbar = trailingToolbar
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredItems: [Item] {
        guard !trimmedSearch.isEmpty else { return items }
        return items.filter {
            searchableText($0).localizedCaseInsensitiveContains(trimmedSearch)
        }
    }

    private var countHeaderTitle: String {
        let countLabel = filteredItems.count == 1
            ? "1 \(entitySingularName)"
            : "\(filteredItems.count) \(entityPluralName)"
        return countLabel + (!trimmedSearch.isEmpty ? " - filtering \"\(trimmedSearch)\"" : "")
    }

    var body: some View {
        entityList
            .navigationTitle(navigationTitle)
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    trailingToolbar()
                }
            }
            .safeAreaBar(edge: .bottom) {
                bottomSearchAndCreateBar
            }
            .background(
                OutsideTapKeyboardDismisser(
                    isActive: focusedItemID != nil || isSearchFocused,
                    onTapOutside: dismissActiveKeyboardAndAcceptEdit
                )
                .frame(width: 0, height: 0)
            )
            .confirmationDialog(
                "Delete \(entitySingularName)?",
                isPresented: $isDeleteDialogPresented,
                presenting: itemPendingDeletion
            ) { item in
                let title = searchableText(item)
                Button("Delete \"\(title)\"", role: .destructive) {
                    deleteItem(item)
                }
                Button("Cancel", role: .cancel) {
                    itemPendingDeletion = nil
                }
            } message: { item in
                let title = searchableText(item)
                Text("This will permanently remove \"\(title)\" and cannot be undone.")
            }
            .onChange(of: isDeleteDialogPresented) { _, isPresented in
                if !isPresented {
                    itemPendingDeletion = nil
                }
            }
            .onChange(of: focusedItemID) { oldID, newID in
                handleFocusChange(from: oldID, to: newID)
            }
            .sheet(item: $messagePendingShare) { message in
                MessageComposeView(body: message.body)
                    .ignoresSafeArea()
            }
    }

    private func handleFocusChange(from oldID: Item.ID?, to newID: Item.ID?) {
        guard let oldID, oldID != newID else { return }
        guard let oldItem = items.first(where: { $0.id == oldID }) else { return }
        finalizeAndSave(oldItem)
    }

    private func dismissActiveKeyboardAndAcceptEdit() {
        if let activeID = focusedItemID {
            lastEditDismissDate = .now
            if let activeItem = items.first(where: { $0.id == activeID }) {
                finalizeAndSave(activeItem)
            }
            focusedItemID = nil
        }
        isSearchFocused = false
        resignFirstResponder()
    }

    private var entityList: some View {
        List {
            Section {
                if filteredItems.isEmpty {
                    emptyStateView
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredItems) { item in
                        rowContent(item, $focusedItemID) {
                            finalizeAndSave(item)
                            focusedItemID = nil
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let activeID = focusedItemID {
                                if activeID != item.id {
                                    dismissActiveKeyboardAndAcceptEdit()
                                }
                            } else if Date.now.timeIntervalSince(lastEditDismissDate) > 0.25 {
                                onSelect(item)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                itemPendingDeletion = item
                                isDeleteDialogPresented = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)

                            if let shareItem {
                                ShareLink(item: shareItem(item), preview: SharePreview(searchableText(item))) {
                                    Label("Export", systemImage: "square.and.arrow.up")
                                }
                                .tint(.accentColor)
                            }

                            if let shareSummary {
                                Button {
                                    messagePendingShare = ShareableMessage(body: shareSummary(item))
                                } label: {
                                    Image(systemName: "doc.text")
                                }
                                .tint(.green)
                                .accessibilityLabel("Share Summary")
                            }
                        }
                    }
                }
            } header: {
                Text(countHeaderTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.bottom, 4)
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .frame(maxWidth: horizontalSizeClass == .regular ? 840 : .infinity)
        .frame(maxWidth: .infinity)
    }

    private struct ShareableMessage: Identifiable {
        let id = UUID()
        let body: String
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if trimmedSearch.isEmpty {
            ContentUnavailableView(
                "No \(entityPluralName)",
                systemImage: "folder.badge.questionmark",
                description: Text(emptyDescription)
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

                    TextField(searchPrompt, text: $searchText)
                        .focused($isSearchFocused)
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
                    onCreate { newItem in
                        completeCreation(newItem)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(addButtonLabel)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: horizontalSizeClass == .regular ? 840 : .infinity)
        .frame(maxWidth: .infinity)
    }
    
    private func completeCreation(_ newItem: Item) {
        if !searchText.isEmpty {
            searchText = ""
        }

        let newItemID = newItem.id
        withAnimation {
            modelContext.insert(newItem)
        }
        persistenceStatus.save(modelContext)

        Task { @MainActor in
            focusedItemID = newItemID
        }
    }

    private func deleteItem(_ item: Item) {
        onDelete(item)
        withAnimation {
            modelContext.delete(item)
        }
        persistenceStatus.save(modelContext)
        itemPendingDeletion = nil
    }

    private func finalizeAndSave(_ item: Item) {
        finalizeItem(item, items)
        persistenceStatus.save(modelContext)
    }
}
func resignFirstResponder() {
    UIApplication.shared.sendAction(
        #selector(UIResponder.resignFirstResponder),
        to: nil,
        from: nil,
        for: nil
    )
}

struct OutsideTapKeyboardDismisser: UIViewRepresentable {
    var isActive: Bool
    var onTapOutside: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isActive: isActive, onTapOutside: onTapOutside)
    }

    func makeUIView(context: Context) -> HelperView {
        let view = HelperView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: HelperView, context: Context) {
        context.coordinator.isActive = isActive
        context.coordinator.onTapOutside = onTapOutside
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: HelperView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class HelperView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isActive: Bool
        var onTapOutside: () -> Void
        private weak var attachedWindow: UIWindow?
        private var tapRecognizer: UITapGestureRecognizer?

        init(isActive: Bool, onTapOutside: @escaping () -> Void) {
            self.isActive = isActive
            self.onTapOutside = onTapOutside
        }

        func attach(to window: UIWindow?) {
            guard attachedWindow !== window else { return }
            detach()
            guard let window else { return }
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
            attachedWindow = window
            tapRecognizer = recognizer
        }

        func detach() {
            if let recognizer = tapRecognizer, let window = attachedWindow {
                window.removeGestureRecognizer(recognizer)
            }
            tapRecognizer = nil
            attachedWindow = nil
        }

        @objc private func handleTap() {
            onTapOutside()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard isActive else { return false }
            var currentView = touch.view
            while let view = currentView {
                if view is UITextField || view is UITextView {
                    return false
                }
                currentView = view.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}

