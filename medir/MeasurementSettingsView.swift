import SwiftUI

enum MeasurementUnit: String, CaseIterable, Identifiable {
    case feet
    case meters

    var id: String { rawValue }

    var label: String {
        switch self {
        case .feet: "ft."
        case .meters: "m."
        }
    }

    var areaLabel: String {
        switch self {
        case .feet: "sq. ft."
        case .meters: "sq. m."
        }
    }

    static func storedValue(_ rawValue: String) -> MeasurementUnit {
        MeasurementUnit(rawValue: rawValue) ?? .feet
    }
}

struct MeasurementSettingsView: View {
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    @AppStorage("squareUnitsPerRoll") private var squareUnitsPerRoll = 100.0

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    var body: some View {
        Form {
            Section("Measurements") {
                Picker("Units", selection: $measurementUnit) {
                    ForEach(MeasurementUnit.allCases) { unit in
                        Text(unit.label).tag(unit.rawValue)
                    }
                }
                .pickerStyle(.menu)

                HStack {
                    Text("Square units per roll")
                    Spacer()
                    TextField("100", value: $squareUnitsPerRoll, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100)
                }

                Text("\(selectedUnit.areaLabel) per roll")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inlineLarge)
    }
}
