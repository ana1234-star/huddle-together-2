import SwiftUI

/// Routes launch, welcome, account, onboarding, and the main tabs.
struct ContentView: View {
    @EnvironmentObject private var session: HuddleSession

    var body: some View {
        Group {
            switch session.phase {
            case .loading:
                ProgressView("Opening Huddle: Together")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HuddleTheme.cream.ignoresSafeArea())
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
        .safeAreaInset(edge: .top) {
            if let message = session.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message)
                    Button("Dismiss") { session.dismissError() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(HuddleTheme.beige)
                .foregroundStyle(HuddleTheme.ink)
            }
        }
        .task { await session.restore() }
    }
}
