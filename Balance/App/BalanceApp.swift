import SwiftData
import SwiftUI

@main
struct BalanceApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema(AppSchema.models)
        // Stored only on this device: no CloudKit, no servers.
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        do {
            container = try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("Could not open the database: \(error)")
        }
        WatchLink.shared.activate()
        FoodDatabase.shared.loadIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Color.accentColor)
        }
        .modelContainer(container)
    }
}
