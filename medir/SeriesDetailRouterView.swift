//
//  SeriesDetailRouterView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import SwiftUI

struct SeriesDetailRouterView: View {
    @Bindable var series: MeasurementSeries

    var body: some View {
        switch series.kind {
        case .distance:
            DistanceSeriesDetailView(series: series)
        case .area:
            AreaSeriesDetailView(series: series)
        }
    }
}

struct DistanceSeriesDetailView: View {
    @Bindable var series: MeasurementSeries
    @State private var distanceText: String = ""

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
                series.measurements.insert(
                    .distance(distance: EditableNumber(value: value)),
                    at: 0
                )
                distanceText = ""
                return true
            },
            onOpenStatistics: {}
        ) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Length")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField(
                    "###",
                    text: $distanceText
                )
                .keyboardType(.decimalPad)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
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
    }
}

struct AreaSeriesDetailView: View {
    @Bindable var series: MeasurementSeries
    @State private var firstText: String = ""
    @State private var secondText: String = ""
    @State private var isStatisticsPresented: Bool = false
    @State private var areaPerRoll: Double = 100 // sq. ft.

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
        "Area this measurement: \(areaString) sq. ft."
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
                series.measurements.insert(
                    .area(
                        first: EditableNumber(value: v1),
                        second: EditableNumber(value: v2)
                    ),
                    at: 0
                )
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
            AreaStatisticsPopupView(series: series, totalArea: Double(areaString) ?? Double.infinity, areaPerRoll: areaPerRoll)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private func areaInputBox(title: String, text: Binding<String>) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("###", text: text)
                .keyboardType(.decimalPad)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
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

struct AreaStatisticsPopupView: View {
    let series: MeasurementSeries
    let totalArea: Double
    let areaPerRoll: Double
    var rolls: Double {
        totalArea / areaPerRoll
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text("Area Statistics")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    // TODO: Stub — share/export area statistics
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Share Area Statistics")
            }

            HStack(spacing: 14) {
                statCard(title: "### Rolls")
                statCard(title: "### Squares")
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
        )
    }

    private func statCard(title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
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
