import SwiftUI

@main
struct TestrunApp: App {
    @State private var store = CampusStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .preferredColorScheme(.light)
                .tint(CampusTheme.orange)
        }
    }
}
