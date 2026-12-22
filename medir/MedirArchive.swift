import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let medirArchive = UTType(exportedAs: "com.connorjlink.medir-archive", conformingTo: .json)
}

struct MedirArchiveFile: Transferable, Sendable {
    let document: MedirArchiveDocument
    let filename: String

    @MainActor init(project: Project) {
        document = MedirArchiveDocument(project: ProjectArchive(project))
        filename = Self.filename(for: project.name)
    }

    @MainActor init(series: MeasurementSeries) {
        document = MedirArchiveDocument(
            series: SeriesArchive(series),
            projectName: series.project?.name
        )
        filename = Self.filename(for: series.name)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .medirArchive) { archive in
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("MedirExports", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )

            let url = directory.appendingPathComponent(archive.filename)
            try MedirArchiveCodec.encode(archive.document).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }

    private static func filename(for name: String) -> String {
        let safeName = name
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return "\(safeName.isEmpty ? "Medir-Export" : safeName).medir"
    }
}

nonisolated struct MedirArchiveDocument: Codable, Sendable {
    static let format = "com.connorjlink.medir.archive"
    static let currentVersion = 1

    let format: String
    let version: Int
    let project: ProjectArchive?
    let series: SeriesArchive?
    let projectName: String?

    init(project: ProjectArchive) {
        format = Self.format
        version = Self.currentVersion
        self.project = project
        series = nil
        projectName = nil
    }

    init(series: SeriesArchive, projectName: String?) {
        format = Self.format
        version = Self.currentVersion
        project = nil
        self.series = series
        self.projectName = projectName
    }
}

nonisolated struct ProjectArchive: Codable, Sendable {
    let id: UUID
    let name: String
    let lastModified: Date
    let series: [SeriesArchive]

    @MainActor init(_ project: Project) {
        id = project.id
        name = project.name
        lastModified = project.lastModified
        series = (project.series ?? [])
            .map { SeriesArchive($0) }
            .sorted { $0.id.uuidString < $1.id.uuidString }
    }
}

nonisolated struct SeriesArchive: Codable, Sendable {
    let id: UUID
    let name: String
    let kind: MeasurementKind
    let lastModified: Date
    let measurements: [MeasurementArchive]

    @MainActor init(_ series: MeasurementSeries) {
        id = series.id
        name = series.name
        kind = series.kind
        lastModified = series.lastModified
        measurements = series.measurements.map { MeasurementArchive($0) }
    }
}

nonisolated struct MeasurementArchive: Codable, Sendable {
    let id: UUID
    let firstValue: Double
    let secondValue: Double
    let firstStruckValue: Double?
    let secondStruckValue: Double?

    @MainActor init(_ measurement: MeasurementEntry) {
        id = measurement.id
        firstValue = measurement.firstValue
        secondValue = measurement.secondValue
        firstStruckValue = measurement.firstStruckValue
        secondStruckValue = measurement.secondStruckValue
    }
}

enum MedirArchiveCodec {
    nonisolated static func encode(_ document: MedirArchiveDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSince1970)
        }
        return try encoder.encode(document)
    }

    static func importProject(from data: Data) throws -> Project {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            return Date(timeIntervalSince1970: try container.decode(Double.self))
        }
        let document = try decoder.decode(MedirArchiveDocument.self, from: data)

        guard document.format == MedirArchiveDocument.format else {
            throw ArchiveError.unsupportedFormat
        }
        guard document.version == MedirArchiveDocument.currentVersion else {
            throw ArchiveError.unsupportedVersion(document.version)
        }
        guard (document.project == nil) != (document.series == nil) else {
            throw ArchiveError.invalidContents
        }

        if let project = document.project {
            return project.makeModel()
        }
        guard let series = document.series else {
            throw ArchiveError.invalidContents
        }
        let project = Project(
            name: document.projectName ?? series.name,
            lastModified: series.lastModified
        )
        project.series = [series.makeModel(project: project)]
        return project
    }

    private enum ArchiveError: LocalizedError {
        case unsupportedFormat
        case unsupportedVersion(Int)
        case invalidContents

        var errorDescription: String? {
            switch self {
            case .unsupportedFormat:
                "This file is not a Medir share archive."
            case .unsupportedVersion(let version):
                "This Medir archive uses unsupported version \(version)."
            case .invalidContents:
                "This Medir archive does not contain exactly one project or measurement series."
            }
        }
    }
}

private extension ProjectArchive {
    func makeModel() -> Project {
        let project = Project(id: id, name: name, lastModified: lastModified)
        let seriesModels = series.map { $0.makeModel(project: project) }
        project.series = seriesModels
        return project
    }
}

private extension SeriesArchive {
    func makeModel(project: Project? = nil) -> MeasurementSeries {
        let series = MeasurementSeries(
            id: id,
            name: name,
            kind: kind,
            lastModified: lastModified,
            project: project
        )
        series.measurements = measurements.map {
            $0.makeModel(series: series)
        }
        return series
    }
}

private extension MeasurementArchive {
    func makeModel(series: MeasurementSeries) -> MeasurementEntry {
        MeasurementEntry(
            id: id,
            firstValue: firstValue,
            secondValue: secondValue,
            firstStruckValue: firstStruckValue,
            secondStruckValue: secondStruckValue,
            series: series
        )
    }
}

