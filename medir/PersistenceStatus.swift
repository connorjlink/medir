import Foundation
import Observation
import OSLog
import SwiftData

@MainActor
@Observable
final class PersistenceStatus {
    var saveError: String?

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "medir",
        category: "Persistence"
    )

    func save(_ modelContext: ModelContext) {
        guard modelContext.hasChanges else { return }

        do {
            try modelContext.save()
            saveError = nil
        } catch {
            logger.error("Failed to save model changes: \(error.localizedDescription, privacy: .private)")
            saveError = error.localizedDescription
        }
    }

    func retrySave(_ modelContext: ModelContext) {
        saveError = nil
        Task { @MainActor in
            await Task.yield()
            save(modelContext)
        }
    }

    func dismissSaveError() {
        saveError = nil
    }
}
