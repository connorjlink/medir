//
//  MeasurementSeries.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import Foundation
import Observation

enum MeasurementKind: String, CaseIterable, Identifiable {
    case distance
    case area

    var id: String { rawValue }

    var title: String {
        switch self {
        case .distance: "Distance"
        case .area: "Area"
        }
    }
}

enum MeasurementReading: Identifiable {
    case distance(id: UUID = UUID(), meters: Double, label: String = "")
    case area(id: UUID = UUID(), squareMeters: Double, label: String = "")

    var id: UUID {
        switch self {
        case .distance(let id, _, _), .area(let id, _, _):
            return id
        }
    }

    var kind: MeasurementKind {
        switch self {
        case .distance: .distance
        case .area: .area
        }
    }

    var formattedValue: String {
        switch self {
        case .distance(_, let meters, _):
            return meters.formatted(.number.precision(.fractionLength(2))) + " m"
        case .area(_, let sqMeters, _):
            return sqMeters.formatted(.number.precision(.fractionLength(2))) + " m²"
        }
    }
}

@Observable
final class MeasurementSeries: Identifiable, Hashable {
    let id: UUID
    var name: String
    let kind: MeasurementKind
    var measurements: [MeasurementEntry]
    var lastModified: String

    init(
        id: UUID = UUID(),
        name: String,
        kind: MeasurementKind,
        measurements: [MeasurementEntry] = [],
        lastModified: String
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.measurements = measurements.filter { $0.kind == kind }
        self.lastModified = lastModified
    }

    static func == (lhs: MeasurementSeries, rhs: MeasurementSeries) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    var totalValue: Double {
        measurements.reduce(0) { $0 + $1.computedValue }
    }

    func formattedTotalSummary(for unit: MeasurementUnit) -> String {
        let formatted = totalValue.formatted(.number.precision(.fractionLength(0...2)))
        switch kind {
        case .distance:
            return "Distance this series: \(formatted) \(unit.label)"
        case .area:
            return "Area this series: \(formatted) \(unit.areaLabel)"
        }
    }

    static var sampleSeries: [MeasurementSeries] {
        [
            MeasurementSeries(
                name: "North Boundary Line",
                kind: .distance,
                measurements: [
                    .distance(distance: EditableNumber(value: 14.25)),
                    .distance(distance: EditableNumber(value: 18.60))
                ],
                lastModified: "Dec 17"
            ),
            MeasurementSeries(
                name: "Lower Grading Zone",
                kind: .area,
                measurements: [
                    .area(first: EditableNumber(value: 12), second: EditableNumber(value: 9.5)),
                    .area(first: EditableNumber(value: 8), second: EditableNumber(value: 10))
                ],
                lastModified: "Dec 15"
            )
        ]
    }
}

struct EditableNumber: Identifiable, Equatable {
    let id: UUID
    var value: Double
    var struckValue: Double?

    init(id: UUID = UUID(), value: Double, struckValue: Double? = nil) {
        self.id = id
        self.value = value
        self.struckValue = struckValue
    }

    var isStruck: Bool {
        struckValue != nil
    }
}

enum MeasurementEntry: Identifiable, Equatable {
    case distance(id: UUID = UUID(), distance: EditableNumber)
    case area(id: UUID = UUID(), first: EditableNumber, second: EditableNumber)

    var id: UUID {
        switch self {
        case .distance(let id, _), .area(let id, _, _):
            return id
        }
    }

    var kind: MeasurementKind {
        switch self {
        case .distance: .distance
        case .area: .area
        }
    }

    var computedValue: Double {
        switch self {
        case .distance(_, let d):
            return d.value
        case .area(_, let a, let b):
            return a.value * b.value
        }
    }

    func formattedComputedValue(for unit: MeasurementUnit) -> String {
        switch self {
        case .distance:
            return "\(computedValue.formatted(.number.precision(.fractionLength(0...2)))) \(unit.label)"
        case .area:
            return "\(computedValue.formatted(.number.precision(.fractionLength(0...2)))) \(unit.areaLabel)"
        }
    }
}

