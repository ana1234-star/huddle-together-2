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

    /// Links campus posts to the Supabase account that just finished welcome.
    private func connect() {
        guard let accountID = session.accountID else { return }
        store.adoptAccount(
            id: accountID,
            username: session.data.profile.username,
            bio: session.data.profile.bio,
            interests: Array(session.data.profile.interests)
        )
    }
}
