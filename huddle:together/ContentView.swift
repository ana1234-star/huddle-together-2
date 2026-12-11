import SwiftUI

/// Chooses the app's root screen from the current Supabase session state.
struct ContentView: View {
    @EnvironmentObject private var session: HuddleSession

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Group {
                switch session.phase {
                case .loading:
                    ProgressView()
                case .welcome:
                    WelcomeView()
                case .auth:
                    AuthView()
                case .verifyEmail:
                    VerifyEmailView()
                case .onboarding:
                    OnboardingView()
                case .ready:
                    MainTabView()
                }
            }
            .frame(maxWidth: 480, maxHeight: .infinity)
            Spacer(minLength: 0)
        }
        .background(HuddleTheme.cream.ignoresSafeArea())
        .task {
            await session.restore()
        }
    }
}

#Preview("Campus") {
    PreviewCampus()
}

/// Gives the canvas the same shared objects the running app uses.
private struct PreviewCampus: View {
    @StateObject private var session = HuddleSession()

    var body: some View {
        ContentView()
            .environmentObject(session)
            .environmentObject(session.communities)
    }
}
