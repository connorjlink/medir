//
//  MeasurementEntryWorkspaceView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import SwiftData

struct MeasurementEntryWorkspaceView<InputFields: View>: View {
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    let onCancelInputs: () -> Void
    let onContinueInput: () -> Bool
    let onOpenStatistics: () -> Void
    @ViewBuilder let inputFields: () -> InputFields

    // Active strike-edit state for a specific entry + slot ("d", "a", or "b")
    @State private var editingSlot: StrikeEditSession?
    @State private var isKeyboardVisible: Bool = false
    @State private var lastStrikeBeginDate: Date = .distantPast
    @FocusState private var focusedStrikeField: StrikeFieldID?

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    private struct StrikeFieldID: Hashable {
        let entryID: UUID
        let slot: String
    }

    private struct StrikeEditSession: Equatable {
        let entryID: UUID
        let slot: String
        let originalValue: Double
        var draftText: String
    }

    var body: some View {
        VStack(spacing: 18) {
            inputFields()
                .padding(.horizontal, 16)

            actionButtonsRow
                .padding(.horizontal, 16)

            historyList
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
        )
        .background(
            OutsideTapKeyboardDismisser(
                isActive: editingSlot != nil || focusedStrikeField != nil || isKeyboardVisible,
                onTapOutside: handleOutsideTap
            )
            .frame(width: 0, height: 0)
        )
        .navigationTitle(series.name)
        .toolbarTitleDisplayMode(.inlineLarge)
        .navigationBarBackButtonHidden(false)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
    }

    private var actionButtonsRow: some View {
        HStack(spacing: 16) {
            Button {
                commitAndDismissStrikeEdit()
                onCancelInputs()
            } label: {
                Text("Cancel")
                    .font(.headline)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)

            Button {
                commitAndDismissStrikeEdit()
                _ = onContinueInput()
            } label: {
                Text("Submit")
                    .font(.headline)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
        }
    }

    private var historyList: some View {
        List {
            Section {
                if series.measurements.isEmpty {
                    emptyHistoryCard
                } else {
                    summaryRow
                    ForEach(series.measurements) { entry in
                        historyRow(for: entry)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollIndicators(.visible)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyHistoryCard: some View {
        VStack(spacing: 0) {
            summaryAction
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            Divider()
                .padding(.leading, 16)

            ContentUnavailableView(
                "No Measurements",
                systemImage: "ruler",
                description: Text("Measurements added to this series will appear here.")
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var summaryRow: some View {
        summaryAction
            .frame(maxWidth: .infinity)
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private var summaryAction: some View {
        Button {
            commitAndDismissStrikeEdit()
            onOpenStatistics()
        } label: {
            summaryLabel
        }
        .buttonStyle(.plain)
    }

    private var summaryLabel: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            Text(series.formattedTotalSummary(for: selectedUnit))
                .font(.headline)
                .foregroundStyle(.primary)
            Image(systemName: "chart.bar.doc.horizontal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func historyRow(for entry: MeasurementEntry) -> some View {
        HStack(spacing: 10) {
            switch series.kind {
            case .distance:
                strikeableNumberBox(
                    entryID: entry.id,
                    slot: "d",
                    number: entry.firstNumber,
                    placeholder: selectedUnit.label
                )
            case .area:
                strikeableNumberBox(
                    entryID: entry.id,
                    slot: "a",
                    number: entry.firstNumber,
                    placeholder: selectedUnit.label
                )
                Text("✕")
                strikeableNumberBox(
                    entryID: entry.id,
                    slot: "b",
                    number: entry.secondNumber,
                    placeholder: selectedUnit.label
                )
            }

            Spacer(minLength: 4)

            Text(entry.formattedComputedValue(for: selectedUnit, kind: series.kind))
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    @ViewBuilder
    private func strikeableNumberBox(
        entryID: UUID,
        slot: String,
        number: EditableNumber,
        placeholder: String
    ) -> some View {
        let isEditingThis = editingSlot?.entryID == entryID && editingSlot?.slot == slot
        let fieldID = StrikeFieldID(entryID: entryID, slot: slot)

        Group {
            if isEditingThis, let session = editingSlot {
                HStack(spacing: 6) {
                    Text(session.originalValue.formatted(.number.precision(.fractionLength(0...2))))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary.opacity(0.75))
                        .strikethrough(true, color: .red)

                    HStack(spacing: 4) {
                        TextField(
                            placeholder,
                            text: Binding(
                                get: { editingSlot?.draftText ?? "" },
                                set: { editingSlot?.draftText = $0 }
                            )
                        )
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.plain)
                        .font(.body.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .focused($focusedStrikeField, equals: fieldID)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minWidth: 36)
                        .onSubmit {
                            commitAndDismissStrikeEdit()
                        }

                        if !session.draftText.isEmpty {
                            Text(placeholder)
                                .font(.body.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Button {
                    beginStrikeEdit(entryID: entryID, slot: slot, currentValue: number.value)
                } label: {
                    HStack(spacing: 6) {
                        if let struck = number.struckValue {
                            Text(struck.formatted(.number.precision(.fractionLength(0...2))))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary.opacity(0.75))
                                .strikethrough(true, color: .red)
                        }

                        Text(number.value.formatted(.number.precision(.fractionLength(0...2))))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                    }
                }
                .buttonStyle(.borderless)
                .tint(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minWidth: 84)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.tertiarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.5), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
    }

    private func beginStrikeEdit(entryID: UUID, slot: String, currentValue: Double) {
        let fieldID = StrikeFieldID(entryID: entryID, slot: slot)
        if let existing = editingSlot {
            if existing.entryID == entryID && existing.slot == slot {
                lastStrikeBeginDate = .now
                focusedStrikeField = fieldID
                return
            }
            // Clicking another box accepts the previous valid edit first
            commitActiveStrikeEdit()
        }

        lastStrikeBeginDate = .now
        editingSlot = StrikeEditSession(
            entryID: entryID,
            slot: slot,
            originalValue: currentValue,
            draftText: ""
        )

        Task { @MainActor in
            focusedStrikeField = fieldID
        }
    }

    private func handleOutsideTap() {
        // Guard against the tap recognizer firing right after a box's onTapGesture began an edit
        if Date.now.timeIntervalSince(lastStrikeBeginDate) < 0.15 {
            return
        }
        commitAndDismissStrikeEdit()
    }

    private func commitAndDismissStrikeEdit() {
        commitActiveStrikeEdit()
        focusedStrikeField = nil
        resignFirstResponder()
    }

    private func commitActiveStrikeEdit() {
        guard let session = editingSlot else { return }
        let trimmed = session.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let newValue = Double(trimmed), newValue.isFinite, newValue > 0 else {
            // Invalid or empty input on submit is treated as cancellation
            cancelActiveStrikeEdit()
            return
        }

        guard let entry = series.measurements.first(where: { $0.id == session.entryID }) else {
            editingSlot = nil
            return
        }

        switch (series.kind, session.slot) {
        case (.distance, "d"), (.area, "a"):
            entry.firstStruckValue = session.originalValue
            entry.firstValue = newValue
        case (.area, "b"):
            entry.secondStruckValue = session.originalValue
            entry.secondValue = newValue

        default:
            cancelActiveStrikeEdit()
            return
        }

        series.markModified()
        persistenceStatus.save(modelContext)
        editingSlot = nil
    }

    private func cancelActiveStrikeEdit() {
        // Clicking off without committing a valid replacement number cancels strike-through
        editingSlot = nil
    }

}
