import SwiftUI

/// Introduces Huddle: Together before the existing account screens.
struct AppIntroView: View {
    /// Opens account creation on the existing Supabase sign-up form.
    var onCreateAccount: () -> Void
    /// Opens the existing Supabase sign-in form.
    var onLogIn: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("huddle: together")
                    .font(.system(size: 40, weight: .regular))
                    .padding(.top, 36)
                Text("Find your people. Build your community.")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(HuddleTheme.orange)
                Text("College is about more than classes. It's about finding your people, discovering new interests, and being part of something. Huddle: Together helps you find communities, start conversations, and build connections that last.")
                    .font(.body)
                    .foregroundStyle(HuddleTheme.forest)
                VStack(alignment: .leading, spacing: 10) {
                    introPoint("Discover communities based on shared interests.")
                    introPoint("Join conversations with other students.")
                    introPoint("Find smaller groups of people with similar interests.")
                    introPoint("Create your own communities.")
                }
                .padding(.top, 8)
                Button(action: onCreateAccount) {
                    PrimaryLabel(title: "Create Account", icon: "person.badge.plus")
                }
                .padding(.top, 12)
                Button(action: onLogIn) {
                    Text("Log In")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(HuddleTheme.pale, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
            .padding(24)
        }
        .huddleScreen()
    }

    /// One short line in the introduction.
    /// - Parameter text: The sentence to show.
    /// - Returns: A labeled row.
    private func introPoint(_ text: String) -> some View {
        Label(text, systemImage: "circle.fill")
            .font(.subheadline)
            .foregroundStyle(HuddleTheme.forest)
            .labelStyle(IntroPointStyle())
    }
}

/// Keeps introduction bullets small and aligned with the body text.
private struct IntroPointStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon
                .font(.system(size: 6))
                .foregroundStyle(HuddleTheme.orange)
            configuration.title
        }
    }
}
