//
//  SeriesDetailRouterView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI
import SwiftData

struct SeriesDetailRouterView: View {
    let projectName: String
    @Bindable var series: MeasurementSeries

    var body: some View {
        switch series.kind {
        case .distance:
            DistanceSeriesDetailView(projectName: projectName, series: series)
        case .area:
            AreaSeriesDetailView(projectName: projectName, series: series)
        }
    }
}
struct DistanceSeriesDetailView: View {
    let projectName: String
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @State private var distanceText: String = ""
    @State private var isStatisticsPresented: Bool = false
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    var body: some View {
        MeasurementEntryWorkspaceView(
            series: series,
            onCancelInputs: {
                distanceText = ""
            },
            onContinueInput: {
                let trimmed = distanceText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let value = Double(trimmed), value.isFinite, value > 0 else {
                    return false
                }
                let measurement = MeasurementEntry.distance(distance: EditableNumber(value: value))
                modelContext.insert(measurement)
                series.addMeasurement(measurement)
                persistenceStatus.save(modelContext)
                distanceText = ""
                return true
            },
            onOpenStatistics: {
                isStatisticsPresented = true
            }
        ) {
            VStack(spacing: 8) {
                Text("Length")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                UnitAwareMeasurementField(
                    text: $distanceText,
                    unit: selectedUnit,
                    font: .title2.weight(.semibold)
                )
                .keyboardType(.decimalPad)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
                )
            }
        }
        .sheet(isPresented: $isStatisticsPresented) {
            DistanceStatisticsSheetView(
                projectName: projectName,
                series: series,
                totalDistance: series.totalValue,
                unit: selectedUnit
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

struct AreaSeriesDetailView: View {
    let projectName: String
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @State private var firstText: String = ""
    @State private var secondText: String = ""
    @State private var isStatisticsPresented: Bool = false
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    @AppStorage("squareUnitsPerRoll") private var squareUnitsPerRoll = 100.0

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    private var a: Double {
        Double(firstText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Double.infinity
    }
    
    private var b: Double {
        Double(secondText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Double.infinity
    }
    
    private var areaString: String {
        if a.isFinite, b.isFinite, a > 0, b > 0 {
            return (a * b).formatted(.number.precision(.fractionLength(0...2)))
        }
        return "N/A"
    }
    
    private var previewAreaText: String {
        "Area this measurement: \(areaString) \(selectedUnit.areaLabel)"
    }

    var body: some View {
        MeasurementEntryWorkspaceView(
            series: series,
            onCancelInputs: {
                firstText = ""
                secondText = ""
            },
            onContinueInput: {
                let t1 = firstText.trimmingCharacters(in: .whitespacesAndNewlines)
                let t2 = secondText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let v1 = Double(t1), let v2 = Double(t2),
                      v1.isFinite, v2.isFinite, v1 > 0, v2 > 0 else {
                    return false
                }
                let measurement = MeasurementEntry.area(
                    first: EditableNumber(value: v1),
                    second: EditableNumber(value: v2)
                )
                modelContext.insert(measurement)
                series.addMeasurement(measurement)
                persistenceStatus.save(modelContext)
                firstText = ""
                secondText = ""
                return true
            },
            onOpenStatistics: {
                isStatisticsPresented = true
            }
        ) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    areaInputBox(title: "Length", text: $firstText)
                    areaInputBox(title: "Width", text: $secondText)
                }

                Text(previewAreaText)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
        }
        .sheet(isPresented: $isStatisticsPresented) {
            AreaStatisticsSheetView(
                projectName: projectName,
                series: series,
                totalArea: series.totalValue,
                areaPerRoll: squareUnitsPerRoll,
                unit: selectedUnit
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func areaInputBox(title: String, text: Binding<String>) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            UnitAwareMeasurementField(
                text: text,
                unit: selectedUnit,
                font: .title3.weight(.semibold)
            )
                .keyboardType(.decimalPad)
                .padding(.vertical, 26)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
                )
        }
    }
}

struct AreaStatisticsSheetView: View {
    let projectName: String
    let series: MeasurementSeries
    let totalArea: Double
    let areaPerRoll: Double
    let unit: MeasurementUnit

    private var materialEstimate: AreaMaterialEstimate {
        AreaMaterialEstimate(totalArea: totalArea, areaPerRoll: areaPerRoll)
    }

    private var formattedTotalArea: String {
        totalArea.formatted(.number.precision(.fractionLength(0...2)))
    }

    private var formattedAreaPerRoll: String {
        areaPerRoll.formatted(.number.precision(.fractionLength(0...2)))
    }

    private var shareMessageBody: String {
        """
        \(projectName): \(series.name)
        \(formattedTotalArea) \(unit.areaLabel)
        \(materialEstimate.rolls) rolls
        \(materialEstimate.squares) squares
        """
    }

    var body: some View {
        MeasurementStatisticsSheetView(
            title: "Area Statistics",
            projectName: projectName,
            seriesName: series.name,
            measurementTitle: "Total area",
            measurementValue: "\(formattedTotalArea) \(unit.areaLabel)",
            shareMessage: shareMessageBody
        ) {
            Section("Estimated materials") {
                LabeledContent("Area per roll") {
                    Text("\(formattedAreaPerRoll) \(unit.areaLabel)")
                        .monospacedDigit()
                }
                LabeledContent(materialEstimate.rolls == 1 ? "Roll" : "Rolls", value: "\(materialEstimate.rolls)")
                LabeledContent(materialEstimate.squares == 1 ? "Square" : "Squares", value: "\(materialEstimate.squares)")
            }
        }
    }
}

struct DistanceStatisticsSheetView: View {
    let projectName: String
    let series: MeasurementSeries
    let totalDistance: Double
    let unit: MeasurementUnit

    private var formattedTotalDistance: String {
        totalDistance.formatted(.number.precision(.fractionLength(0...2)))
    }

    private var shareMessageBody: String {
        """
        \(projectName): \(series.name)
        \(formattedTotalDistance) \(unit.label)
        """
    }

    var body: some View {
        MeasurementStatisticsSheetView(
            title: "Distance Statistics",
            projectName: projectName,
            seriesName: series.name,
            measurementTitle: "Total distance",
            measurementValue: "\(formattedTotalDistance) \(unit.label)",
            shareMessage: shareMessageBody
        ) {
            EmptyView()
        }
    }
}

private struct MeasurementStatisticsSheetView<AdditionalSections: View>: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let projectName: String
    let seriesName: String
    let measurementTitle: String
    let measurementValue: String
    let shareMessage: String
    @ViewBuilder let additionalSections: () -> AdditionalSections

    var body: some View {
        NavigationStack {
            List {
                Section("Measurement") {
                    LabeledContent("Project", value: projectName)
                    LabeledContent("Series", value: seriesName)
                    LabeledContent(measurementTitle) {
                        Text(measurementValue)
                            .monospacedDigit()
                    }
                }

                additionalSections()
            }
            .listStyle(.insetGrouped)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MessageShareButton(message: shareMessage, title: "Share Statistics")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct UnitAwareMeasurementField: View {
    @Binding var text: String
    let unit: MeasurementUnit
    let font: Font

    var body: some View {
        TextField(unit.label, text: $text)
            .font(font)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.trailing, text.isEmpty ? 0 : 38)
            .overlay(alignment: .trailing) {
                if !text.isEmpty {
                    Text(unit.label)
                        .font(font)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 18)
                }
            }
    }
}
