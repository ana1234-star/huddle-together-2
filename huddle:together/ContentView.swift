import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var session: HuddleSession
    @State private var onboardingPath: [Int] = []
    @State private var accountEntry: AccountEntry?

    var body: some View {
        Group {
            switch session.phase {
            case .loading:
                ProgressView().huddleScreen()
            case .signedOut:
                if let accountEntry {
                    SignInView(creatingAccount: accountEntry == .create) {
                        self.accountEntry = nil
                    }
                } else {
                    AppIntroView(
                        onCreateAccount: { accountEntry = .create },
                        onLogIn: { accountEntry = .signIn }
                    )
                }
            case .onboarding:
                NavigationStack(path: $onboardingPath) {
                    WelcomeView()
                        .navigationDestination(for: Int.self) { step in
                            OnboardingView(step: step, data: $session.data, path: $onboardingPath)
                        }
                }
            case .ready:
                CampusRoot()
            }
        }
        .tint(HuddleTheme.orange)
        .preferredColorScheme(.light)
        .safeAreaInset(edge: .top) {
            if let message = session.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message).font(.caption)
                    Button("Dismiss") { session.dismissError() }
                        .font(.caption.bold())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(HuddleTheme.pale)
            }
        }
        .task { await session.restore() }
        .onChange(of: session.phase) { _, phase in
            if phase != .signedOut {
                accountEntry = nil
            }
        }
    }
}

/// Which existing account screen should follow the introduction.
private enum AccountEntry {
    case create
    case signIn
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
    @EnvironmentObject private var session: HuddleSession
    @State private var tab = HuddleTab.home
    @State private var path: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: $path) {
                Group {
                    switch tab {
                    case .home: HomeView(data: $data)
                    case .discover: DiscoverView(data: $data)
                    case .huddles: MyHuddlesView(data: $data)
                    case .profile: ProfileView(data: $data)
                    }
                }
                .navigationDestination(for: String.self) { huddleID in
                    if let huddle = Huddle.samples.first(where: { $0.id == huddleID }) {
                        ConversationView(huddle: huddle, data: $data)
                    }
                }
            }
            HStack {
                ForEach(HuddleTab.allCases) { item in
                    Button {
                        tab = item
                        path = []
                    } label: {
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
        }
        .background(HuddleTheme.cream.ignoresSafeArea())
        .onChange(of: session.pendingHuddleID) { _, huddleID in
            guard let huddleID else { return }
            tab = .huddles
            path = [huddleID]
            session.pendingHuddleID = nil
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(HuddleSession())
}
