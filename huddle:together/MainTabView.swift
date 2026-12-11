import SwiftUI

/// Home, Discover, Huddles, and Profile stay available while a forum is open.
struct MainTabView: View {
    @Environment(CampusStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            Group {
                switch store.selectedTab {
                case .home:
                    NavigationStack { HomeFeedView() }
                case .discover:
                    NavigationStack { CampusDiscoverView() }
                case .huddles:
                    NavigationStack { HuddlesView() }
                case .profile:
                    NavigationStack { CampusProfileView() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            CampusTabBar(selection: store.selectedTab) { tab in
                store.select(tab: tab)
            }
        }
        .background(CampusTheme.background)
        .alert(
            "Could not save",
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { isPresented in
                    if isPresented == false { store.clearError() }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.lastError ?? "Campus data could not be saved on this device.")
        }
    }
}
