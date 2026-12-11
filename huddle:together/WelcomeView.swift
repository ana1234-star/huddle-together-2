import SwiftUI

/// Introduces Huddle: Together before account creation or sign-in.
struct WelcomeView: View {
    @EnvironmentObject private var session: HuddleSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("huddle: together")
                    .font(HuddleTheme.title)
                    .padding(.top, 28)
                Text("Find your people. Build your community.")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Text("College is about more than classes. It's about finding your people, discovering new interests, and being part of something. Huddle: Together helps you find communities, start conversations, and build connections that last.")
                    .font(HuddleTheme.body)
                VStack(alignment: .leading, spacing: 12) {
                    welcomePoint("Discover communities based on shared interests.")
                    welcomePoint("Join conversations with other students.")
                    welcomePoint("Find smaller groups and create your own.")
                }
                .padding(.top, 8)
                HuddleButton(title: "Create Account") {
                    session.showAuth(creating: true)
                }
                .padding(.top, 12)
                HuddleButton(title: "Log In", filled: false) {
                    session.showAuth(creating: false)
                }
            }
            .padding(24)
        }
        .huddleScreen()
    }

    /// One short line on the welcome screen.
    /// - Parameter text: The sentence to show.
    /// - Returns: A row with an orange mark.
    private func welcomePoint(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(HuddleTheme.orange)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.subheadline)
        }
    }
}
