import SwiftData
import SwiftUI

@main
struct CoffeeNotesApp: App {
    private let container: ModelContainer

    init() {
        // UI tests start with an empty, temporary library so they never touch real notes.
        let testing = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        do {
            container = try ModelContainer(
                for: Coffee.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: testing)
            )
            // If this fails, it is tried again the next time the app opens.
            try? Coffee.convertOldBags(in: container.mainContext)
        } catch {
            fatalError("Could not open the coffee library: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
        }
        .modelContainer(container)
    }
}
