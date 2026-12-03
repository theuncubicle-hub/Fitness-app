import SwiftData
import UserNotifications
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
        WorkoutRemote.setUp(container)
        Reminders.setUp(container)
        WaterSync.setUp(container)
        WatchPlanSync.setUp(container)
        UNUserNotificationCenter.current().delegate = NotificationGate.shared
        FoodDatabase.shared.loadIfNeeded()
        // Wake for new steps (even in the background) so the widgets stay current.
        let container = self.container
        Task { @MainActor in
            let context = container.mainContext
            guard let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first, profile.healthEnabled else { return }
            HealthManager.shared.isEnabled = true
            HealthManager.shared.watchSteps {
                Task { @MainActor in
                    await Walking.refreshSteps(context)
                    WidgetSync.update(context)
                }
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
