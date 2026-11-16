import SwiftUI

struct ContentView: View {
    // A single saved JSON value keeps the profile, membership and messages together.
    //hi
    @AppStorage("huddle.localData.v1") private var savedData = Data()
    @State private var data = LocalData()
    @State private var loaded = false
    @State private var onboardingPath: [Int] = []

    var body: some View {
        Group {
            if !loaded {
                ProgressView().huddleScreen()
            } else if data.completedOnboarding {
                MainTabs(data: $data)
            } else {
                NavigationStack(path: $onboardingPath) {
                    WelcomeView()
                        .navigationDestination(for: Int.self) { step in
                            OnboardingView(step: step, data: $data, path: $onboardingPath)
                        }
                }
            }
        }
        .tint(HuddleTheme.orange)
        .preferredColorScheme(.light)
        .task {
            guard !loaded else { return }
            if let restored = try? JSONDecoder().decode(LocalData.self, from: savedData) {
                data = restored
                data.migrateInterests()
            }
            loaded = true
        }
        .onChange(of: data) { _, updated in
            if loaded, let encoded = try? JSONEncoder().encode(updated) {
                savedData = encoded
            }
        }
    }
}

enum HuddleTab: String, CaseIterable, Identifiable {
    case home = "Home", discover = "Discover", huddles = "Huddles", profile = "Profile"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: "house"
        case .discover: "safari"
        case .huddles: "bubble.left.and.bubble.right"
        case .profile: "person"
        }
    }
}

struct MainTabs: View {
    @Binding var data: LocalData
    @State private var tab = HuddleTab.home

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                Group {
                    switch tab {
                    case .home: HomeView(data: $data)
                    case .discover: DiscoverView(data: $data)
                    case .huddles: MyHuddlesView(data: $data)
                    case .profile: ProfileView(data: $data)
                    }
                }
            }.id(tab)
            // A custom bar preserves the flat, warm appearance of the reference.
            HStack {
                ForEach(HuddleTab.allCases) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 5) {
                            Image(systemName: item.icon).font(.system(size: 18, weight: .light))
                                .frame(width: 48, height: 27)
                                .background(tab == item ? HuddleTheme.yellow : .clear, in: Capsule())
                            Text(item.rawValue).font(.system(size: 10))
                        }
                        .foregroundStyle(tab == item ? HuddleTheme.orange : HuddleTheme.muted)
                        .frame(maxWidth: .infinity).frame(minHeight: 48)
                    }.accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(HuddleTheme.cream)
            .overlay(alignment: .top) { HuddleTheme.border.opacity(0.4).frame(height: 1) }
        }.background(HuddleTheme.cream.ignoresSafeArea())
    }
}

#Preview {
    ContentView()
}
