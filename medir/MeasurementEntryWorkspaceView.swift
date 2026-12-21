//
//  MeasurementEntryWorkspaceView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI

enum HistoryDrawerPosition: CaseIterable {
    case closed
    case halfOpen
    case open
}

struct MeasurementEntryWorkspaceView<InputFields: View>: View {
    @Bindable var series: MeasurementSeries
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    let onCancelInputs: () -> Void
    let onContinueInput: () -> Bool
    let onOpenStatistics: () -> Void
    @ViewBuilder let inputFields: () -> InputFields

    @State private var drawerPosition: HistoryDrawerPosition = .halfOpen
    @State private var dragOffset: CGFloat = 0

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
        GeometryReader { proxy in
            let totalHeight = proxy.size.height

            ZStack(alignment: .bottom) {
                VStack(spacing: 18) {
                    inputFields()

                    actionButtonsRow

                    Spacer(minLength: drawerHeight(for: .closed, totalHeight: totalHeight) + 12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                historyDrawer(totalHeight: totalHeight)
            }
        }
        .ignoresSafeArea(.keyboard)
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
                if onContinueInput() {
                    series.lastModified = formattedToday()
                }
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

    private func historyDrawer(totalHeight: CGFloat) -> some View {
        let baseHeight = drawerHeight(for: drawerPosition, totalHeight: totalHeight)
        let currentHeight = max(
            drawerHeight(for: .closed, totalHeight: totalHeight),
            min(totalHeight, baseHeight - dragOffset)
        )

        return VStack(spacing: 10) {
            // Drag handle
            Capsule()
                .fill(Color(.tertiaryLabel))
                .frame(width: 44, height: 5)
                .padding(.top, 10)
                .onTapGesture {
                    cycleDrawerPosition()
                }

            Group {
                if series.kind == .area {
                    Button {
                        commitAndDismissStrikeEdit()
                        onOpenStatistics()
                    } label: {
                        HStack(spacing: 6) {
                            Text(series.formattedTotalSummary(for: selectedUnit))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                                .underline(color: Color(.separator))
                            Image(systemName: "chart.bar.doc.horizontal")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(series.formattedTotalSummary(for: selectedUnit))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                }
            }
            .padding(.horizontal, 16)

            // Scrollable history list
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array(series.measurements.enumerated()), id: \.element.id) { index, entry in
                        historyRow(for: entry, at: index)

                        if index < series.measurements.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.visible)
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: .infinity)
        .frame(height: currentHeight)
        .background(
            Color(.secondarySystemGroupedBackground)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 12, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
                .ignoresSafeArea(edges: .bottom)
        )
        .gesture(
            DragGesture()
                .onChanged { value in
                    dragOffset = value.translation.height
                }
                .onEnded { value in
                    let finalHeight = baseHeight - value.translation.height
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        drawerPosition = nearestPosition(for: finalHeight, totalHeight: totalHeight, velocityY: value.predictedEndTranslation.height - value.translation.height)
                        dragOffset = 0
                    }
                }
        )
    }

    @ViewBuilder
    private func historyRow(for entry: MeasurementEntry, at index: Int) -> some View {
        HStack(spacing: 10) {
            switch entry {
            case .distance(_, let number):
                strikeableNumberBox(
                    entryIndex: index,
                    slot: "d",
                    number: number,
                    placeholder: selectedUnit.label
                )
            case .area(_, let first, let second):
                strikeableNumberBox(
                    entryIndex: index,
                    slot: "a",
                    number: first,
                    placeholder: selectedUnit.label
                )
                Text("✕")
                strikeableNumberBox(
                    entryIndex: index,
                    slot: "b",
                    number: second,
                    placeholder: selectedUnit.label
                )
            }

            Spacer(minLength: 4)

            Text(entry.formattedComputedValue(for: selectedUnit))
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func strikeableNumberBox(
        entryIndex: Int,
        slot: String,
        number: EditableNumber,
        placeholder: String
    ) -> some View {
        let entryID = series.measurements[entryIndex].id
        let isEditingThis = editingSlot?.entryID == entryID && editingSlot?.slot == slot
        let fieldID = StrikeFieldID(entryID: entryID, slot: slot)

        HStack(spacing: 6) {
            if isEditingThis, let session = editingSlot {
                // Struck original number in red strikethrough + grayed out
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
            } else {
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
        .onTapGesture {
            beginStrikeEdit(entryID: entryID, slot: slot, currentValue: number.value)
        }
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

        guard let entryIndex = series.measurements.firstIndex(where: { $0.id == session.entryID }) else {
            editingSlot = nil
            return
        }

        switch series.measurements[entryIndex] {
        case .distance(let id, var d) where session.slot == "d":
            d.struckValue = session.originalValue
            d.value = newValue
            series.measurements[entryIndex] = .distance(id: id, distance: d)

        case .area(let id, var a, let b) where session.slot == "a":
            a.struckValue = session.originalValue
            a.value = newValue
            series.measurements[entryIndex] = .area(id: id, first: a, second: b)

        case .area(let id, let a, var b) where session.slot == "b":
            b.struckValue = session.originalValue
            b.value = newValue
            series.measurements[entryIndex] = .area(id: id, first: a, second: b)

        default:
            break
        }

        series.lastModified = formattedToday()
        editingSlot = nil
    }

    private func cancelActiveStrikeEdit() {
        // Clicking off without committing a valid replacement number cancels strike-through
        editingSlot = nil
    }

    private func drawerHeight(for position: HistoryDrawerPosition, totalHeight: CGFloat) -> CGFloat {
        switch position {
        case .closed:
            return 84
        case .halfOpen:
            return totalHeight * 0.44
        case .open:
            return totalHeight * 0.94
        }
    }

    private func cycleDrawerPosition() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            switch drawerPosition {
            case .closed: drawerPosition = .halfOpen
            case .halfOpen: drawerPosition = .open
            case .open: drawerPosition = .halfOpen
            }
        }
    }

    private func nearestPosition(for height: CGFloat, totalHeight: CGFloat, velocityY: CGFloat) -> HistoryDrawerPosition {
        if velocityY < -180 {
            return drawerPosition == .closed ? .halfOpen : .open
        }
        if velocityY > 180 {
            return drawerPosition == .open ? .halfOpen : .closed
        }
        let candidates: [(HistoryDrawerPosition, CGFloat)] = HistoryDrawerPosition.allCases.map {
            ($0, abs(drawerHeight(for: $0, totalHeight: totalHeight) - height))
        }
        return candidates.min(by: { $0.1 < $1.1 })?.0 ?? .halfOpen
    }

    private func formattedToday() -> String {
        Date.now.formatted(.dateTime.month(.abbreviated).day(.twoDigits))
    }
}
