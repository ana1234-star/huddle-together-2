import SwiftUI

/// Shows the campus after Huddle Together has signed the person in with Supabase.
struct CampusRoot: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var store = CampusStore()

    var body: some View {
        MainTabView()
            .environment(store)
            .onAppear(perform: connect)
            .onChange(of: session.data.profile.username) { _, _ in connect() }
    }

    /// Keeps the campus prototype from inventing an account before forums use Supabase.
    private func connect() {}
}
