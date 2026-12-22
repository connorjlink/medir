//
//  MeasurementSeries.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import Foundation
import SwiftData

enum MeasurementKind: String, CaseIterable, Identifiable, Codable, Sendable {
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

struct AreaMaterialEstimate {
    let rolls: Int
    let squares: Int

    init(totalArea: Double, areaPerRoll: Double) {
        guard totalArea.isFinite, totalArea > 0, areaPerRoll.isFinite, areaPerRoll > 0 else {
            rolls = 0
            squares = 0
            return
        }

        let estimatedRolls = ceil(totalArea / areaPerRoll)
        guard estimatedRolls < Double(Int.max) else {
            rolls = Int.max
            squares = Int.max / 3 + (Int.max % 3 == 0 ? 0 : 1)
            return
        }

        rolls = Int(estimatedRolls)
        squares = rolls / 3 + (rolls % 3 == 0 ? 0 : 1)
    }
}

@Model
final class Project: Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var lastModified: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \MeasurementSeries.project)
    var series: [MeasurementSeries]? = []

    var measurementSeriesCount: Int {
        series?.count ?? 0
    }

    var formattedLastModified: String {
        lastModified.formatted(.dateTime.month(.abbreviated).day(.twoDigits))
    }

    init(
        id: UUID = UUID(),
        name: String,
        lastModified: Date = .now,
        series: [MeasurementSeries] = []
    ) {
        self.id = id
        self.name = name
        self.lastModified = lastModified
        self.series = series
    }

    func markModified() {
        lastModified = .now
    }

    static func == (lhs: Project, rhs: Project) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

@Model
final class MeasurementSeries: Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var kindRawValue: String = MeasurementKind.distance.rawValue
    var lastModified: Date = Date()
    var project: Project?
    @Relationship(deleteRule: .cascade, inverse: \MeasurementEntry.series)
    var entries: [MeasurementEntry]? = []

    var kind: MeasurementKind {
        guard let kind = MeasurementKind(rawValue: kindRawValue) else {
            preconditionFailure("Unsupported measurement kind: \(kindRawValue)")
        }
        return kind
    }

    var measurements: [MeasurementEntry] {
        get { entries ?? [] }
        set { entries = newValue }
    }

    var formattedLastModified: String {
        lastModified.formatted(.dateTime.month(.abbreviated).day(.twoDigits))
    }

    init(
        id: UUID = UUID(),
        name: String,
        kind: MeasurementKind,
        measurements: [MeasurementEntry] = [],
        lastModified: Date = .now,
        project: Project? = nil
    ) {
        self.id = id
        self.name = name
        self.kindRawValue = kind.rawValue
        self.lastModified = lastModified
        self.project = project
        self.entries = measurements
    }

    var totalValue: Double {
        measurements.reduce(0) { $0 + $1.computedValue(for: kind) }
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

    func addMeasurement(_ measurement: MeasurementEntry) {
        measurement.series = self
        measurements.insert(measurement, at: 0)
        markModified()
    }

    func markModified() {
        lastModified = .now
        project?.markModified()
    }

    static func == (lhs: MeasurementSeries, rhs: MeasurementSeries) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct EditableNumber: Equatable {
    var value: Double
    var struckValue: Double?
}

@Model
final class MeasurementEntry: Identifiable, Hashable {
    var id: UUID = UUID()
    var firstValue: Double = 0
    var secondValue: Double = 0
    var firstStruckValue: Double?
    var secondStruckValue: Double?
    var series: MeasurementSeries?

    var firstNumber: EditableNumber {
        get { EditableNumber(value: firstValue, struckValue: firstStruckValue) }
        set {
            firstValue = newValue.value
            firstStruckValue = newValue.struckValue
        }
    }

    var secondNumber: EditableNumber {
        get { EditableNumber(value: secondValue, struckValue: secondStruckValue) }
        set {
            secondValue = newValue.value
            secondStruckValue = newValue.struckValue
        }
    }

    init(
        id: UUID = UUID(),
        firstValue: Double,
        secondValue: Double = 0,
        firstStruckValue: Double? = nil,
        secondStruckValue: Double? = nil,
        series: MeasurementSeries? = nil
    ) {
        self.id = id
        self.firstValue = firstValue
        self.secondValue = secondValue
        self.firstStruckValue = firstStruckValue
        self.secondStruckValue = secondStruckValue
        self.series = series
    }

    static func distance(id: UUID = UUID(), distance: EditableNumber) -> MeasurementEntry {
        MeasurementEntry(
            id: id,
            firstValue: distance.value,
            firstStruckValue: distance.struckValue
        )
    }

    static func area(
        id: UUID = UUID(),
        first: EditableNumber,
        second: EditableNumber
    ) -> MeasurementEntry {
        MeasurementEntry(
            id: id,
            firstValue: first.value,
            secondValue: second.value,
            firstStruckValue: first.struckValue,
            secondStruckValue: second.struckValue
        )
    }

    func computedValue(for kind: MeasurementKind) -> Double {
        switch kind {
        case .distance:
            firstValue
        case .area:
            firstValue * secondValue
        }
    }

    func formattedComputedValue(for unit: MeasurementUnit, kind: MeasurementKind) -> String {
        let value = computedValue(for: kind)
        let formatted = value.formatted(.number.precision(.fractionLength(0...2)))
        switch kind {
        case .distance:
            return "\(formatted) \(unit.label)"
        case .area:
            return "\(formatted) \(unit.areaLabel)"
        }
    }

    static func == (lhs: MeasurementEntry, rhs: MeasurementEntry) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
