import SwiftUI
import SwiftData

@main
struct MyApp: App {
    @State private var persistenceStatus = PersistenceStatus()

    private let modelContainer: ModelContainer = {
        let schema = Schema([
            Project.self,
            MeasurementSeries.self,
            MeasurementEntry.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            cloudKitDatabase: .none
        )

        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            container.mainContext.autosaveEnabled = false
            return container
        } catch {
            fatalError("Failed to create the SwiftData model container: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(persistenceStatus)
                .modelContainer(modelContainer)
        }
    }
}
